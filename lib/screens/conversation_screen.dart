import 'dart:async';

import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../messaging/widgets/signs_sheet.dart';
import '../services/sentence_service.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';
import '../widgets/custom_error_ui.dart';
import 'camera_translate_screen.dart';

/// Two-sided conversation between a Deaf person and a hearing person.
///
///  * Hearing person speaks  -> microphone -> speech-to-text -> big text bubble
///  * Deaf person signs      -> camera sign detection -> text -> spoken aloud
///    (or types the message) -> text bubble + spoken aloud
class _Msg {
  final String text;
  final bool fromDeaf;
  const _Msg(this.text, this.fromDeaf);
}

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key});

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final List<_Msg> _messages = [];
  final ScrollController _scroll = ScrollController();
  final TextEditingController _input = TextEditingController();
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final SentenceService _sentences = SentenceService();

  bool _sttReady = false;
  bool _listening = false;
  String _partial = '';
  bool _urdu = false; // language of the hearing person's speech
  // Show what the hearing person said as signs right away, for a Deaf person
  // who cannot read the text.
  bool _autoSigns = true;

  @override
  void initState() {
    super.initState();
    _tts.setSpeechRate(0.45);
    _tts.awaitSpeakCompletion(true);
  }

  @override
  void dispose() {
    _finishTimer?.cancel();
    _stt.cancel();
    _tts.stop();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  void _add(String text, bool fromDeaf) {
    final t = text.trim();
    if (t.isEmpty) return;
    setState(() => _messages.add(_Msg(t, fromDeaf)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  bool _hasUrdu(String s) => RegExp(r'[؀-ۿ]').hasMatch(s);

  Future<void> _speak(String text) async {
    try {
      if (_listening) {
        await _stt.cancel();
        _finishTimer?.cancel();
        if (mounted) setState(() { _listening = false; _partial = ''; });
      }
      await _tts.stop();
      var lang = _hasUrdu(text) ? 'ur-PK' : 'en-US';
      if (lang == 'ur-PK' && await _tts.isLanguageAvailable(lang) != true) {
        lang = 'en-US';
        if (mounted) {
          CustomErrorUI.showSnackBar(context,
              'Urdu voice is not installed – install it in Text-to-speech settings');
        }
      }
      await _tts.setLanguage(lang);
      await _tts.setVolume(1.0);
      await _tts.speak(text);
    } catch (_) {}
  }

  // ─── Deaf side ────────────────────────────────────────────────────────────

  void _sendTyped() {
    final t = _input.text.trim();
    if (t.isEmpty) return;
    _input.clear();
    _add(t, true);
    _speak(t);
  }

  Future<void> _signToText() async {
    final text = await Navigator.push<String>(
      context,
      MaterialPageRoute(
          builder: (_) => const CameraTranslateScreen(pickMode: true)),
    );
    if (text != null && text.trim().isNotEmpty) {
      var msg = text.trim();
      // Several loose sign words -> one proper sentence (AI, offline fallback).
      if (msg.split(RegExp(r'\s+')).length > 1) {
        try {
          final r = await _sentences.build(msg);
          if (r.text.isNotEmpty) msg = r.text;
        } catch (_) {}
      }
      if (!mounted) return;
      _add(msg, true);
      _speak(msg);
    }
  }

  // ─── Hearing side ─────────────────────────────────────────────────────────

  Timer? _finishTimer;
  String _lastWords = '';

  /// Picks the recogniser locale that really exists on this phone.
  Future<String?> _pickLocale() async {
    try {
      final locales = await _stt.locales();
      final want = _urdu ? 'ur' : 'en';
      final ids = locales.map((l) => l.localeId).toList();
      for (final pref in _urdu ? ['ur_PK', 'ur-PK', 'ur_IN'] : ['en_US', 'en-US']) {
        if (ids.contains(pref)) return pref;
      }
      for (final id in ids) {
        if (id.toLowerCase().startsWith(want)) return id;
      }
      if (_urdu && mounted) {
        CustomErrorUI.showSnackBar(context,
            'Urdu speech recognition is not installed on this phone. Install it in Google app → Settings → Voice → Languages.');
      }
    } catch (_) {}
    return null; // let the system use its default language
  }

  Future<bool> _ensureStt() async {
    if (_sttReady) return true;
    _sttReady = await _stt.initialize(
      onStatus: (s) {
        if ((s == 'done' || s == 'notListening') && mounted && _listening) {
          // The final result can arrive just after this status – wait briefly.
          _finishTimer?.cancel();
          _finishTimer = Timer(const Duration(milliseconds: 600), _finishListening);
        }
      },
      onError: (e) {
        if (!mounted) return;
        if (_lastWords.trim().isEmpty && _partial.trim().isEmpty) {
          setState(() {
            _listening = false;
            _partial = '';
          });
          final quiet = e.errorMsg == 'error_no_match' ||
              e.errorMsg == 'error_speech_timeout';
          CustomErrorUI.showSnackBar(
              context,
              quiet
                  ? "Couldn't hear anything – tap the mic and speak clearly"
                  : 'Speech recognition error: ${e.errorMsg}');
        } else {
          _finishListening();
        }
      },
    );
    return _sttReady;
  }

  Future<void> _toggleListen() async {
    if (_listening) {
      await _stt.stop();
      _finishTimer?.cancel();
      _finishTimer = Timer(const Duration(milliseconds: 700), _finishListening);
      return;
    }
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      if (mounted) {
        CustomErrorUI.showSnackBar(context, 'Microphone permission is needed');
      }
      return;
    }
    if (!await _ensureStt()) {
      if (mounted) {
        CustomErrorUI.showSnackBar(
            context, 'Speech recognition is not available on this phone');
      }
      return;
    }
    await _tts.stop(); // never listen to our own voice
    final locale = await _pickLocale();
    _lastWords = '';
    if (!mounted) return;
    setState(() {
      _listening = true;
      _partial = '';
    });
    await _stt.listen(
      listenOptions: SpeechListenOptions(
          localeId: locale,
          listenFor: const Duration(minutes: 2),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation),
      onResult: (r) {
        _lastWords = r.recognizedWords;
        if (mounted) setState(() => _partial = r.recognizedWords);
        if (r.finalResult) {
          _finishTimer?.cancel();
          _finishTimer = Timer(const Duration(milliseconds: 150), _finishListening);
        }
      },
    );
  }

  void _finishListening() {
    _finishTimer?.cancel();
    if (!mounted || !_listening) return;
    final text = (_lastWords.isNotEmpty ? _lastWords : _partial).trim();
    _lastWords = '';
    setState(() {
      _listening = false;
      _partial = '';
    });
    if (text.isEmpty) return;
    _add(text, false);
    // Hearing person's words -> signs for the Deaf person.
    if (_autoSigns) showSignsSheet(context, text);
  }

  // ─── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : AppColors.darkBlue;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: WarmBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              _header(titleColor),
              Expanded(child: _chat(isDark)),
              _controls(isDark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(Color titleColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded,
                color: titleColor, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Text('Conversation',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Poppins',
                    color: titleColor)),
          ),
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: tl('Clear chat'),
              icon: Icon(Icons.delete_outline_rounded, color: titleColor),
              onPressed: () => setState(_messages.clear),
            ),
        ],
      ),
    );
  }

  Widget _chat(bool isDark) {
    if (_messages.isEmpty && !_listening) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.forum_rounded,
                  size: 56, color: AppColors.primary.withValues(alpha: 0.35)),
              const SizedBox(height: 14),
              Text(
                'Hearing person: tap the mic and speak. The words also\n'
                'appear as signs, so a Deaf person who cannot read can follow.\n'
                'Deaf person: sign to the camera or type; it is spoken aloud.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    fontFamily: 'Poppins',
                    color: isDark ? Colors.white60 : AppColors.textMedium),
              ),
            ],
          ),
        ),
      );
    }
    final extra = _listening ? 1 : 0;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      itemCount: _messages.length + extra,
      itemBuilder: (_, i) {
        if (i == _messages.length) {
          return _bubble(
              _partial.isEmpty ? 'Listening…' : _partial, false, isDark,
              faded: true);
        }
        final m = _messages[i];
        return _bubble(m.text, m.fromDeaf, isDark,
            onTap: () => _speak(m.text),
            onSigns: m.fromDeaf ? null : () => showSignsSheet(context, m.text));
      },
    );
  }

  Widget _bubble(String text, bool fromDeaf, bool isDark,
      {bool faded = false, VoidCallback? onTap, VoidCallback? onSigns}) {
    final bg = fromDeaf
        ? AppColors.primary
        : (isDark ? const Color(0xFF293044) : Colors.white);
    final fg = fromDeaf
        ? Colors.white
        : (isDark ? Colors.white : AppColors.darkBlue);
    return Align(
      alignment: fromDeaf ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          constraints:
              BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: faded ? bg.withValues(alpha: 0.6) : bg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(fromDeaf ? 20 : 4),
              bottomRight: Radius.circular(fromDeaf ? 4 : 20),
            ),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 3)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(fromDeaf ? 'Deaf person' : 'Hearing person',
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Poppins',
                      color: fg.withValues(alpha: 0.65))),
              const SizedBox(height: 2),
              Text(text,
                  style: TextStyle(
                      fontSize: 20,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Poppins',
                      color: fg)),
              if (onSigns != null) ...[
                const SizedBox(height: 6),
                InkWell(
                  onTap: onSigns,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.sign_language_rounded,
                          size: 18, color: AppColors.secondary),
                      const SizedBox(width: 4),
                      Text('Show signs',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Poppins',
                              color: isDark
                                  ? AppColors.secondary
                                  : AppColors.primary)),
                    ]),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(bool isDark) {
    final fill = isDark ? const Color(0xFF141B2E) : Colors.white;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: glassFill(isDark),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: glassRim(isDark))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Deaf side: type or sign
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendTyped(),
                  style: const TextStyle(fontFamily: 'Poppins', fontSize: 14),
                  decoration: InputDecoration(
                    hintText: tl('Deaf person: type a message…'),
                    hintStyle: const TextStyle(
                        fontFamily: 'Poppins', fontSize: 13),
                    filled: true,
                    fillColor: fill,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _roundBtn(Icons.send_rounded, AppColors.primary, _sendTyped),
              const SizedBox(width: 8),
              _roundBtn(Icons.front_hand_rounded, AppColors.secondary,
                  _signToText,
                  tooltip: tl('Sign with camera')),
            ],
          ),
          const SizedBox(height: 12),
          // Hearing side: language + mic
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _langChip('English', !_urdu, () => setState(() => _urdu = false)),
              _langChip('اردو', _urdu, () => setState(() => _urdu = true)),
              Tooltip(
                message: _autoSigns
                    ? 'Signs show automatically'
                    : 'Tap to show signs automatically',
                child: _langChip('✋ Auto', _autoSigns,
                    () => setState(() => _autoSigns = !_autoSigns)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _toggleListen,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: _listening ? AppColors.error : AppColors.primary,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded,
                      color: Colors.white, size: 22),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                        _listening ? 'Stop' : 'Hearing person: Speak',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'Poppins',
                            fontSize: 14)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundBtn(IconData icon, Color color, VoidCallback onTap,
      {String? tooltip}) {
    return Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }

  Widget _langChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: AppColors.primary.withValues(alpha: active ? 1 : 0.35)),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFamily: 'Poppins',
                color: active ? Colors.white : AppColors.primary)),
      ),
    );
  }
}
