import '../../l10n/app_lang.dart';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Text;
import '../../l10n/text.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../services/speech_controller.dart';
import '../../theme/app_colors.dart';
import '../../widgets/custom_error_ui.dart';
import '../../widgets/glass.dart';
import '../chat_repository.dart';
import '../messaging_hub.dart';
import '../models.dart';
import '../social_repository.dart';
import '../widgets/common.dart';
import '../widgets/gesture_compose.dart';
import '../widgets/signs_sheet.dart';
import '../sign_clip.dart';
import 'sign_record_screen.dart';
import 'user_profile_screen.dart';

/// WhatsApp-style one-to-one chat with a connected user, with a prominent
/// "Sign" button that turns camera gestures into a message (after preview).
class ChatScreen extends StatefulWidget {
  final String otherUid;
  const ChatScreen({super.key, required this.otherUid});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final _chat = ChatRepository.instance;
  final _social = SocialRepository.instance;
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final SpeechController _speech = SpeechController();

  // Voice typing: speak and the words are typed into the message box.
  final stt.SpeechToText _stt = stt.SpeechToText();
  bool _sttReady = false;
  bool _listening = false;
  String _dictationBase = '';

  late final String _me = FirebaseAuth.instance.currentUser!.uid;
  late final String _convId = pairId(_me, widget.otherUid);

  final List<StreamSubscription> _subs = [];
  StreamSubscription<List<ChatMessage>>? _msgSub;

  SocialProfile? _other;
  Conversation? _conv;
  Connection? _connection;
  bool _iBlocked = false;
  bool _blockedMe = false;
  List<ChatMessage>? _messages;
  Object? _error;
  int _limit = 50;
  bool _convReady = false;
  bool _msgErrored = false;

  ReplyRef? _replyTo;
  bool _emojiOpen = false;
  String? _speakingId;

  // Typing indicator state.
  DateTime _lastTypingSent = DateTime(2000);
  Timer? _typingStop;
  bool _typingSent = false;
  DateTime? _otherTypingSeenAt;
  DateTime? _otherTypingValue;
  Timer? _typingRefresh;
  String? _lastReadMarkFor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MessagingHub.instance.activeConversationId = _convId;
    _speech.init();
    _speech.addListener(_onSpeech);
    _scroll.addListener(_onScroll);
    _subs.addAll([
      _social.watchProfile(widget.otherUid).listen(
          (p) => setState(() => _other = p),
          onError: (_) {}),
      _social.watchConnectionWith(widget.otherUid).listen((c) {
        setState(() => _connection = c);
        if (c?.accepted == true && !_convReady) _openConversation();
      }, onError: (e) => setState(() => _error = e)),
      _social.watchIBlocked(widget.otherUid).listen(
          (b) => setState(() => _iBlocked = b),
          onError: (_) {}),
      _social.watchBlockedMe(widget.otherUid).listen(
          (b) => setState(() => _blockedMe = b),
          onError: (_) {}),
      _chat.watchConversation(_convId).listen(_onConversation,
          onError: (_) {/* not created yet / no access */}),
    ]);
    _listenMessages();
    _input.addListener(() => setState(() {}));
    _focus.addListener(() {
      if (_focus.hasFocus && _emojiOpen) setState(() => _emojiOpen = false);
    });
  }

  Future<void> _openConversation() async {
    try {
      await _chat.ensureConversation(widget.otherUid);
      if (mounted) setState(() => _convReady = true);
    } catch (e) {
      // History may still be readable; the composer explains the problem.
    }
  }

  void _listenMessages() {
    _msgSub?.cancel();
    _msgSub = _chat.watchMessages(_convId, limit: _limit).listen((list) {
      setState(() {
        _messages = list;
        _error = null;
        _msgErrored = false;
      });
      _maybeMarkRead();
    }, onError: (e) {
      // A conversation that doesn't exist yet reads as permission-denied;
      // the listener ends, so _onConversation re-subscribes once it exists.
      setState(() {
        _messages ??= const [];
        _msgErrored = true;
      });
    });
  }

  void _onConversation(Conversation? c) {
    if (c == null) return;
    if (_msgErrored) {
      _msgErrored = false;
      _listenMessages();
    }
    final t = c.typing[widget.otherUid];
    if (t != _otherTypingValue) {
      _otherTypingValue = t;
      _otherTypingSeenAt = t == null ? null : DateTime.now();
      _typingRefresh?.cancel();
      if (t != null) {
        _typingRefresh = Timer(const Duration(seconds: 6), () {
          if (mounted) setState(() => _otherTypingSeenAt = null);
        });
      }
    }
    setState(() {
      _conv = c;
      _convReady = true;
    });
    _maybeMarkRead();
  }

  bool get _otherTyping =>
      _otherTypingSeenAt != null &&
      DateTime.now().difference(_otherTypingSeenAt!).inSeconds < 6;

  void _maybeMarkRead() {
    final c = _conv;
    if (c == null) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final lm = c.lastMessage;
    final needs = c.unreadFor(_me) > 0 ||
        (lm != null &&
            lm.senderId != _me &&
            lm.createdAt != null &&
            (c.readAt[_me] == null || c.readAt[_me]!.isBefore(lm.createdAt!)));
    final key = '${lm?.messageId}-${c.unreadFor(_me)}';
    if (!needs || key == _lastReadMarkFor) return;
    _lastReadMarkFor = key;
    _chat.markRead(_convId).catchError((_) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _lastReadMarkFor = null;
      _maybeMarkRead();
    } else {
      _stopTyping();
    }
  }

  void _onScroll() {
    final m = _messages;
    if (m == null || m.length < _limit) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) {
      _limit += 50;
      _listenMessages();
    }
  }

  void _onSpeech() {
    if (!_speech.isSpeaking && _speakingId != null && mounted) {
      setState(() => _speakingId = null);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (MessagingHub.instance.activeConversationId == _convId) {
      MessagingHub.instance.activeConversationId = null;
    }
    _stopTyping();
    for (final s in _subs) {
      s.cancel();
    }
    _msgSub?.cancel();
    _typingStop?.cancel();
    _typingRefresh?.cancel();
    _speech.removeListener(_onSpeech);
    _speech.dispose();
    _stt.cancel();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ─── State helpers ────────────────────────────────────────────────────────

  bool get _canMessage =>
      _connection?.accepted == true && !_iBlocked && !_blockedMe && _convReady;

  String get _otherName => _other?.name ?? 'Ishara user';

  // ─── Typing ───────────────────────────────────────────────────────────────

  void _onTyping(String value) {
    if (!_canMessage) return;
    if (value.trim().isEmpty) {
      _stopTyping();
      return;
    }
    final now = DateTime.now();
    if (now.difference(_lastTypingSent).inSeconds >= 3) {
      _lastTypingSent = now;
      _typingSent = true;
      _chat.setTyping(_convId, true).catchError((_) {});
    }
    _typingStop?.cancel();
    _typingStop = Timer(const Duration(seconds: 4), _stopTyping);
  }

  void _stopTyping() {
    _typingStop?.cancel();
    if (!_typingSent) return;
    _typingSent = false;
    _lastTypingSent = DateTime(2000);
    _chat.setTyping(_convId, false).catchError((_) {});
  }

  // ─── Sending ──────────────────────────────────────────────────────────────

  void _send(String text, {String source = 'text'}) {
    final t = text.trim();
    if (t.isEmpty || !_canMessage) return;
    final reply = _replyTo;
    setState(() => _replyTo = null);
    _typingSent = false;
    _typingStop?.cancel();
    // Not awaited: offline sends are queued and show a clock until synced.
    _chat
        .sendMessage(
            convId: _convId,
            other: widget.otherUid,
            text: t,
            source: source,
            replyTo: reply)
        .catchError((Object e) {
      if (mounted) {
        CustomErrorUI.showSnackBar(
            context, 'Message not sent: ${friendlyError(e)}');
      }
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  void _sendTyped() {
    final t = _input.text;
    if (t.trim().isEmpty) return;
    _input.clear();
    _send(t);
  }

  Future<void> _signMessage() async {
    if (!_canMessage) return;
    _focus.unfocus();
    setState(() => _emojiOpen = false);
    final text = await signAndConfirm(context, recipientName: _otherName);
    if (text != null && mounted) {
      _send(text, source: 'gesture');
      CustomErrorUI.showSnackBar(context, 'Signed message sent',
          isError: false);
    }
  }

  /// Record a sign as hand movement and send it; the other person sees it as
  /// an animated hand (for people who cannot read or write).
  Future<void> _sendSignClip() async {
    if (!_canMessage) return;
    _focus.unfocus();
    setState(() => _emojiOpen = false);
    final clip = await Navigator.push<SignClip>(
      context,
      MaterialPageRoute(
          builder: (_) => SignRecordScreen(recipientName: _otherName)),
    );
    if (clip == null || !mounted) return;
    final reply = _replyTo;
    setState(() => _replyTo = null);
    _chat
        .sendSignClip(
            convId: _convId,
            other: widget.otherUid,
            clip: clip.encode(),
            replyTo: reply)
        .catchError((Object e) {
      if (mounted) {
        CustomErrorUI.showSnackBar(
            context, 'Message not sent: ${friendlyError(e)}');
      }
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  /// Speak instead of typing: the recognised words fill the message box, so a
  /// person who can talk can reach someone who reads signs (the other side
  /// can then tap "Signs" on the message).
  Future<void> _toggleMic() async {
    if (!_canMessage) return;
    if (_listening) {
      await _stt.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!_sttReady) {
      _sttReady = await _stt.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted) {
            setState(() => _listening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _listening = false);
        },
      );
      if (!_sttReady) {
        if (mounted) {
          CustomErrorUI.showSnackBar(context,
              'Voice typing is not available. Allow the microphone and try again.');
        }
        return;
      }
    }
    _focus.unfocus();
    _dictationBase = _input.text;
    setState(() {
      _emojiOpen = false;
      _listening = true;
    });
    await _stt.listen(
      localeId: isUrdu ? 'ur_PK' : 'en_US',
      listenFor: const Duration(seconds: 40),
      pauseFor: const Duration(seconds: 4),
      listenOptions: stt.SpeechListenOptions(
          partialResults: true, cancelOnError: true),
      onResult: (r) {
        if (!mounted) return;
        final sep = _dictationBase.isEmpty || _dictationBase.endsWith(' ')
            ? ''
            : ' ';
        _input.text = '$_dictationBase$sep${r.recognizedWords}';
        _input.selection = TextSelection.collapsed(offset: _input.text.length);
        setState(() {});
      },
    );
  }

  void _showSigns(ChatMessage m) {
    if (m.deleted || m.text.trim().isEmpty) return;
    showSignsSheet(context, m.text);
  }

  // ─── Message actions ──────────────────────────────────────────────────────

  Future<void> _speak(ChatMessage m) async {
    if (_speakingId == m.id) {
      await _speech.stop();
      setState(() => _speakingId = null);
      return;
    }
    setState(() => _speakingId = m.id);
    await _speech.speak(m.text);
  }

  void _reply(ChatMessage m) {
    if (!_canMessage || m.deleted) return;
    HapticFeedback.selectionClick();
    setState(() => _replyTo =
        ReplyRef(id: m.id, text: m.text, senderId: m.senderId));
    _focus.requestFocus();
  }

  Future<void> _showActions(ChatMessage m) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mine = m.senderId == _me;
    HapticFeedback.mediumImpact();
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1B2236) : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        Widget item(String id, IconData icon, String label,
                {Color? color}) =>
            ListTile(
              leading: Icon(icon, color: color ?? AppColors.primary),
              title: Text(label,
                  style: poppins(15,
                      weight: FontWeight.w600,
                      color: color ?? titleColor(isDark))),
              onTap: () => Navigator.pop(ctx, id),
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 8),
            if (!m.deleted) ...[
              if (_canMessage) item('reply', Icons.reply_rounded, 'Reply'),
              item('copy', Icons.copy_rounded, 'Copy text'),
              if (!m.isSign)
                item('signs', Icons.sign_language_rounded, 'Show in signs'),
              item('listen', Icons.volume_up_rounded, 'Listen'),
            ],
            item('delete_me', Icons.delete_outline_rounded, 'Delete for me',
                color: AppColors.error),
            if (mine && !m.deleted && !m.pending)
              item('delete_all', Icons.delete_forever_rounded,
                  'Delete for everyone',
                  color: AppColors.error),
            const SizedBox(height: 8),
          ]),
        );
      },
    );
    if (!mounted || action == null) return;
    try {
      switch (action) {
        case 'reply':
          _reply(m);
        case 'copy':
          await Clipboard.setData(ClipboardData(text: m.text));
          if (mounted) {
            CustomErrorUI.showSnackBar(context, 'Copied', isError: false);
          }
        case 'signs':
          _showSigns(m);
        case 'listen':
          await _speak(m);
        case 'delete_me':
          await _chat.deleteForMe(_convId, m.id);
        case 'delete_all':
          final conv = _conv;
          if (conv != null && await _confirm('Delete for everyone?',
              'This message will be removed for you and $_otherName.')) {
            await _chat.deleteForEveryone(conv, m);
          }
      }
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, friendlyError(e));
    }
  }

  Future<bool> _confirm(String title, String body,
      {String action = 'Delete'}) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: poppins(18, weight: FontWeight.w700)),
        content: Text(body, style: poppins(14)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action,
                  style: const TextStyle(
                      color: AppColors.error, fontWeight: FontWeight.w700))),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _menu(String v) async {
    try {
      switch (v) {
        case 'profile':
          _openProfile();
        case 'clear':
          if (await _confirm('Clear this chat?',
              'Messages are removed from your phone only. $_otherName keeps their copy.',
              action: 'Clear')) {
            await _chat.clearChat(_convId);
          }
        case 'block':
          if (await _confirm('Block $_otherName?',
              'They will not be able to message you or send requests. '
                  'Your connection will be removed.',
              action: 'Block')) {
            await _social.block(widget.otherUid);
          }
        case 'unblock':
          await _social.unblock(widget.otherUid);
      }
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, friendlyError(e));
    }
  }

  void _openProfile() => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => UserProfileScreen(uid: widget.otherUid)));

  // ─── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: !_emojiOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _emojiOpen) setState(() => _emojiOpen = false);
      },
      child: MessagingScaffold(
        title: _otherName,
        titleWidget: _header(isDark),
        actions: [
          PopupMenuButton<String>(
            tooltip: tl('More options'),
            icon: Icon(Icons.more_vert_rounded, color: titleColor(isDark)),
            onSelected: _menu,
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'profile', child: Text('View profile')),
              const PopupMenuItem(value: 'clear', child: Text('Clear chat')),
              PopupMenuItem(
                  value: _iBlocked ? 'unblock' : 'block',
                  child: Text(_iBlocked ? 'Unblock' : 'Block')),
            ],
          ),
        ],
        body: _body(isDark),
        bottom: _composer(isDark),
      ),
    );
  }

  Widget _header(bool isDark) {
    final p = _other;
    final typing = _otherTyping;
    final status = _blockedMe || _iBlocked
        ? ''
        : typing
            ? 'typing…'
            : (p == null ? '' : presenceLabel(p));
    return InkWell(
      onTap: _openProfile,
      borderRadius: BorderRadius.circular(14),
      child: Row(children: [
        UserAvatar(
            profile: p,
            size: 40,
            showPresence: !_blockedMe && !_iBlocked),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_otherName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: poppins(17,
                      weight: FontWeight.w700, color: titleColor(isDark))),
              if (status.isNotEmpty)
                Semantics(
                  liveRegion: typing,
                  child: Text(status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: poppins(12,
                          weight: typing || (p?.isOnlineNow ?? false)
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: typing || (p?.isOnlineNow ?? false)
                              ? AppColors.secondary
                              : subColor(isDark))),
                ),
            ],
          ),
        ),
      ]),
    );
  }

  List<ChatMessage> get _visible {
    final cleared = _conv?.clearedAt[_me];
    return (_messages ?? const <ChatMessage>[])
        .where((m) =>
            !m.deletedFor.contains(_me) &&
            (cleared == null || m.createdAt.isAfter(cleared)))
        .toList();
  }

  Widget _body(bool isDark) {
    if (_messages == null) {
      return _error != null
          ? StateMessage.error(_error, onRetry: _listenMessages)
          : const LoadingState();
    }
    final msgs = _visible;
    if (msgs.isEmpty) {
      return StateMessage(
        icon: Icons.waving_hand_rounded,
        title: 'Say hello to $_otherName',
        message: _canMessage
            ? 'Type a message, or tap the ✋ Sign button to sign it with the camera.'
            : null,
        color: AppColors.secondary,
      );
    }
    // Index of my newest message, to label it "Seen".
    final newestMine = msgs.indexWhere((m) => m.senderId == _me);
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      itemCount: msgs.length + (_otherTyping ? 1 : 0),
      itemBuilder: (_, rawIndex) {
        if (_otherTyping) {
          if (rawIndex == 0) return _typingBubble(isDark);
          rawIndex -= 1;
        }
        final i = rawIndex;
        final m = msgs[i];
        final older = i + 1 < msgs.length ? msgs[i + 1] : null;
        final showDay = older == null ||
            dayLabel(older.createdAt) != dayLabel(m.createdAt);
        final groupedWithOlder = older != null &&
            !showDay &&
            older.senderId == m.senderId &&
            m.createdAt.difference(older.createdAt).inMinutes < 3;
        return Column(children: [
          if (showDay) _daySeparator(dayLabel(m.createdAt), isDark),
          _SwipeToReply(
            enabled: _canMessage && !m.deleted,
            onReply: () => _reply(m),
            child: _bubble(m, isDark,
                tight: groupedWithOlder, showSeen: i == newestMine),
          ),
        ]);
      },
    );
  }

  Widget _daySeparator(String label, bool isDark) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: glassFill(isDark),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: glassRim(isDark)),
            ),
            child: Text(label,
                style: poppins(11.5,
                    weight: FontWeight.w600, color: subColor(isDark))),
          ),
        ),
      );

  Widget _typingBubble(bool isDark) => Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          label: '$_otherName is typing',
          liveRegion: true,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF293044) : Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const _TypingDots(),
          ),
        ),
      );

  Widget _bubble(ChatMessage m, bool isDark,
      {required bool tight, required bool showSeen}) {
    final mine = m.senderId == _me;
    final bg = mine
        ? AppColors.button
        : (isDark ? const Color(0xFF293044) : Colors.white);
    final fg = mine ? Colors.white : titleColor(isDark);
    final meta = mine ? Colors.white70 : subColor(isDark);
    final conv = _conv;
    final receipt = conv == null
        ? (m.pending ? Receipt.pending : Receipt.sent)
        : m.receiptIn(conv, widget.otherUid);
    final speaking = _speakingId == m.id;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (m.isSign)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.sign_language_rounded,
                  size: 14,
                  color: mine ? AppColors.secondary : AppColors.primary),
              const SizedBox(width: 4),
              Text('Sign message',
                  style: poppins(11,
                      weight: FontWeight.w700,
                      color: mine ? AppColors.secondary : AppColors.primary)),
            ]),
          ),
        if (m.fromGesture && !m.deleted)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.front_hand_rounded,
                  size: 13,
                  color: mine ? AppColors.secondary : AppColors.primary),
              const SizedBox(width: 4),
              Text('Signed',
                  style: poppins(11,
                      weight: FontWeight.w700,
                      color: mine ? AppColors.secondary : AppColors.primary)),
            ]),
          ),
        if (m.replyTo != null && !m.deleted) _replyQuote(m.replyTo!, mine, isDark),
        if (m.deleted)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.block_rounded, size: 15, color: meta),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                  mine ? 'You deleted this message' : 'This message was deleted',
                  style: poppins(14.5, color: meta).copyWith(
                      fontStyle: FontStyle.italic)),
            ),
          ])
        else if (m.isSign)
          SignClipPlayer(key: ValueKey('clip_${m.id}'), data: m.signClip)
        else
          Text(m.text,
              style: poppins(16.5,
                  weight: FontWeight.w500, color: fg, height: 1.35)),
        const SizedBox(height: 4),
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (!mine && !m.deleted && !m.isSign) ...[
            Semantics(
              button: true,
              label: 'Show this message in sign language',
              child: InkWell(
                onTap: () => _showSigns(m),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 2, 10, 2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.sign_language_rounded,
                        size: 18, color: AppColors.secondary),
                    const SizedBox(width: 3),
                    Text('Signs',
                        style: poppins(11.5,
                            weight: FontWeight.w700,
                            color: AppColors.secondary)),
                  ]),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: speaking ? 'Stop reading aloud' : 'Read message aloud',
              child: InkWell(
                onTap: () => _speak(m),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 2, 8, 2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(
                        speaking
                            ? Icons.stop_circle_rounded
                            : Icons.volume_up_rounded,
                        size: 17,
                        color: AppColors.primary),
                    const SizedBox(width: 3),
                    Text(speaking ? 'Stop' : 'Listen',
                        style: poppins(11.5,
                            weight: FontWeight.w700,
                            color: AppColors.primary)),
                  ]),
                ),
              ),
            ),
          ],
          Text(clockTime(m.createdAt), style: poppins(10.5, color: meta)),
          if (mine && !m.deleted) ...[
            const SizedBox(width: 4),
            _ReceiptIcon(receipt: receipt),
          ],
        ]),
      ],
    );

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onLongPress: () => _showActions(m),
            onDoubleTap: () => _reply(m),
            child: Container(
              margin: EdgeInsets.only(top: tight ? 2 : 8),
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.8),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(mine ? 20 : 6),
                  bottomRight: Radius.circular(mine ? 6 : 20),
                ),
                border: m.fromGesture && !m.deleted
                    ? Border.all(
                        color: AppColors.secondary.withValues(alpha: 0.7),
                        width: 1.4)
                    : (mine ? null : Border.all(color: glassRim(isDark))),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2)),
                ],
              ),
              child: Semantics(
                label: '${mine ? 'You' : _otherName}'
                    '${m.fromGesture ? ', signed' : ''}: '
                    '${m.deleted ? 'message deleted' : m.text}, '
                    '${clockTime(m.createdAt)}'
                    '${mine ? ', ${_receiptLabel(receipt)}' : ''}',
                child: ExcludeSemantics(child: content),
              ),
            ),
          ),
          if (mine && showSeen && receipt == Receipt.read)
            Padding(
              padding: const EdgeInsets.only(top: 3, right: 4),
              child: Text('Seen',
                  style: poppins(11,
                      weight: FontWeight.w700, color: AppColors.secondary)),
            ),
        ],
      ),
    );
  }

  String _receiptLabel(Receipt r) => switch (r) {
        Receipt.pending => 'sending',
        Receipt.sent => 'sent',
        Receipt.delivered => 'delivered',
        Receipt.read => 'read',
      };

  Widget _replyQuote(ReplyRef r, bool mine, bool isDark) {
    final who = r.senderId == _me ? 'You' : _otherName;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: (mine ? Colors.white : AppColors.primary)
            .withValues(alpha: mine ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border(
            left: BorderSide(
                color: mine ? AppColors.secondary : AppColors.primary,
                width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(who,
              style: poppins(11.5,
                  weight: FontWeight.w700,
                  color: mine ? AppColors.secondary : AppColors.primary)),
          Text(r.text.isEmpty ? 'Deleted message' : r.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: poppins(12.5,
                  color: mine ? Colors.white70 : subColor(isDark))),
        ],
      ),
    );
  }

  // ─── Composer ─────────────────────────────────────────────────────────────

  Widget _composer(bool isDark) {
    final notice = _composerNotice();
    return Container(
      padding: EdgeInsets.fromLTRB(
          10, 8, 10, 8 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: glassFill(isDark),
        border: Border(top: BorderSide(color: glassRim(isDark))),
      ),
      child: notice ??
          Column(mainAxisSize: MainAxisSize.min, children: [
            if (_replyTo != null) _replyBar(isDark),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: _inputField(isDark)),
              const SizedBox(width: 8),
              _signButton(),
              const SizedBox(width: 8),
              _signClipButton(),
              const SizedBox(width: 8),
              _sendButton(),
            ]),
            if (_emojiOpen) _EmojiPanel(onPick: _insertEmoji),
          ]),
    );
  }

  Widget? _composerNotice() {
    if (_connection == null && _messages == null) return null;
    String? text;
    Widget? action;
    if (_iBlocked) {
      text = 'You blocked $_otherName.';
      action = TextButton(
          onPressed: () => _menu('unblock'), child: const Text('Unblock'));
    } else if (_blockedMe || _connection == null) {
      text = "You can't send messages in this chat because you're not "
          'connected with $_otherName.';
    } else if (!_connection!.accepted) {
      text = _connection!.requesterId == _me
          ? 'Your connection request is pending. You can chat once $_otherName accepts.'
          : '$_otherName sent you a connection request. Accept it to chat.';
      action = TextButton(
          onPressed: _openProfile, child: const Text('View profile'));
    } else if (!_convReady) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: LinearProgressIndicator(color: AppColors.primary),
      );
    }
    if (text == null) return null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(children: [
        const Icon(Icons.info_outline_rounded,
            color: AppColors.primary, size: 20),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text,
                style: poppins(13, color: titleColor(isDark), height: 1.4))),
        if (action != null) action,
      ]),
    );
  }

  Widget _replyBar(bool isDark) {
    final r = _replyTo!;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.midnight : AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: const Border(
            left: BorderSide(color: AppColors.secondary, width: 4)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Replying to ${r.senderId == _me ? 'yourself' : _otherName}',
                  style: poppins(12,
                      weight: FontWeight.w700, color: AppColors.secondary)),
              Text(r.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: poppins(13, color: subColor(isDark))),
            ],
          ),
        ),
        IconButton(
          tooltip: tl('Cancel reply'),
          icon: Icon(Icons.close_rounded, color: subColor(isDark)),
          onPressed: () => setState(() => _replyTo = null),
        ),
      ]),
    );
  }

  Widget _inputField(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.midnight : Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: glassRim(isDark)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        IconButton(
          tooltip: _emojiOpen ? 'Show keyboard' : 'Emoji',
          icon: Icon(
              _emojiOpen
                  ? Icons.keyboard_alt_outlined
                  : Icons.emoji_emotions_outlined,
              color: subColor(isDark)),
          onPressed: () {
            if (_emojiOpen) {
              setState(() => _emojiOpen = false);
              _focus.requestFocus();
            } else {
              _focus.unfocus();
              setState(() => _emojiOpen = true);
            }
          },
        ),
        Expanded(
          child: TextField(
            controller: _input,
            focusNode: _focus,
            minLines: 1,
            maxLines: 5,
            maxLength: ChatRepository.maxMessageLength,
            textCapitalization: TextCapitalization.sentences,
            keyboardType: TextInputType.multiline,
            onChanged: _onTyping,
            style: poppins(15.5, color: titleColor(isDark)),
            decoration: InputDecoration(
              hintText: tl('Message'),
              counterText: '',
              hintStyle: poppins(15, color: subColor(isDark)),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
        IconButton(
          tooltip: _listening ? 'Stop voice typing' : 'Speak to type',
          icon: Icon(_listening ? Icons.mic_rounded : Icons.mic_none_rounded,
              color: _listening ? AppColors.error : subColor(isDark)),
          onPressed: _toggleMic,
        ),
      ]),
    );
  }

  Widget _signButton() => Semantics(
        button: true,
        label: 'Sign a message with the camera',
        child: Tooltip(
          message: 'Sign with camera',
          child: Material(
            color: AppColors.secondary,
            shape: const CircleBorder(),
            elevation: 3,
            shadowColor: AppColors.secondary.withValues(alpha: 0.5),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _signMessage,
              child: const SizedBox(
                width: 52,
                height: 52,
                child: Icon(Icons.front_hand_rounded,
                    color: AppColors.midnight, size: 26),
              ),
            ),
          ),
        ),
      );

  /// Records a sign and sends it as an animated hand (no text needed).
  Widget _signClipButton() => Semantics(
        button: true,
        label: 'Record a sign and send it as an animated hand',
        child: Tooltip(
          message: 'Send a sign (no reading needed)',
          child: Material(
            color: AppColors.primary,
            shape: const CircleBorder(),
            elevation: 3,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _sendSignClip,
              child: const SizedBox(
                width: 52,
                height: 52,
                child: Icon(Icons.sign_language_rounded,
                    color: Colors.white, size: 26),
              ),
            ),
          ),
        ),
      );

  Widget _sendButton() {
    final enabled = _input.text.trim().isNotEmpty;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Send message',
      child: Material(
        color: enabled ? AppColors.button : AppColors.button.withValues(alpha: 0.4),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? _sendTyped : null,
          child: const SizedBox(
            width: 52,
            height: 52,
            child: Icon(Icons.send_rounded, color: Colors.white, size: 23),
          ),
        ),
      ),
    );
  }

  void _insertEmoji(String e) {
    final v = _input.value;
    final sel = v.selection.isValid
        ? v.selection
        : TextSelection.collapsed(offset: v.text.length);
    final text = v.text.replaceRange(sel.start, sel.end, e);
    _input.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: sel.start + e.length));
    _onTyping(text);
  }
}

// ─── Small widgets ─────────────────────────────────────────────────────────

class _ReceiptIcon extends StatelessWidget {
  final Receipt receipt;
  const _ReceiptIcon({required this.receipt});

  @override
  Widget build(BuildContext context) {
    return switch (receipt) {
      Receipt.pending =>
        const Icon(Icons.schedule_rounded, size: 14, color: Colors.white70),
      Receipt.sent =>
        const Icon(Icons.check_rounded, size: 16, color: Colors.white70),
      Receipt.delivered =>
        const Icon(Icons.done_all_rounded, size: 16, color: Colors.white70),
      Receipt.read =>
        const Icon(Icons.done_all_rounded, size: 16, color: AppColors.secondary),
    };
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();
  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(
                  alpha: 0.35 +
                      0.65 *
                          (1 - ((_c.value * 3 - i) % 3).clamp(0.0, 1.0))),
              shape: BoxShape.circle,
            ),
          ),
      ]),
    );
  }
}

/// Drag a bubble to the right to reply (like WhatsApp).
class _SwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;
  final bool enabled;
  const _SwipeToReply(
      {required this.child, required this.onReply, required this.enabled});

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  double _dx = 0;
  static const _trigger = 64.0;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return GestureDetector(
      onHorizontalDragUpdate: (d) =>
          setState(() => _dx = (_dx + d.delta.dx).clamp(0.0, 90.0)),
      onHorizontalDragEnd: (_) {
        if (_dx >= _trigger) widget.onReply();
        setState(() => _dx = 0);
      },
      onHorizontalDragCancel: () => setState(() => _dx = 0),
      child: Stack(alignment: Alignment.centerLeft, children: [
        Opacity(
          opacity: (_dx / _trigger).clamp(0.0, 1.0),
          child: const Padding(
            padding: EdgeInsets.only(left: 4),
            child: Icon(Icons.reply_rounded, color: AppColors.secondary),
          ),
        ),
        AnimatedContainer(
          duration: Duration(milliseconds: _dx == 0 ? 180 : 0),
          transform: Matrix4.translationValues(_dx, 0, 0),
          child: widget.child,
        ),
      ]),
    );
  }
}

const _emojis = [
  '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '😊', '😇', '🙂', '😉',
  '😍', '🥰', '😘', '😋', '😜', '🤗', '🤔', '🤭', '😐', '😶', '🙄', '😏',
  '😴', '😌', '😎', '🤓', '🥳', '😢', '😭', '😤', '😠', '😡', '😱', '😳',
  '🥺', '😬', '🤒', '🤕', '👋', '🤚', '✋', '🖐️', '👌', '🤌', '✌️', '🤞',
  '🤟', '🤘', '🤙', '👍', '👎', '👏', '🙌', '🙏', '💪', '👀', '❤️', '🧡',
  '💛', '💚', '💙', '💜', '🤍', '💔', '💯', '✨', '🔥', '🎉', '🎂', '🌹',
  '☀️', '🌙', '⭐', '☕', '🍕', '🍔', '⚽', '🏏', '📚', '✅', '❌', '❓',
];

class _EmojiPanel extends StatelessWidget {
  final ValueChanged<String> onPick;
  const _EmojiPanel({required this.onPick});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: (MediaQuery.of(context).size.height * 0.32).clamp(150.0, 230.0),
      child: GridView.builder(
        padding: const EdgeInsets.only(top: 10),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 8, mainAxisSpacing: 4, crossAxisSpacing: 4),
        itemCount: _emojis.length,
        itemBuilder: (_, i) => InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onPick(_emojis[i]),
          child: Center(
              child: Text(_emojis[i], style: const TextStyle(fontSize: 26))),
        ),
      ),
    );
  }
}
