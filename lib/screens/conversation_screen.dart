import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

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

  bool _sttReady = false;
  bool _listening = false;
  String _partial = '';
  bool _urdu = false; // language of the hearing person's speech

  @override
  void initState() {
    super.initState();
    _tts.setSpeechRate(0.45);
  }

  @override
  void dispose() {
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
      await _tts.stop();
      await _tts.setLanguage(_hasUrdu(text) ? 'ur-PK' : 'en-US');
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
      _add(text, true);
      _speak(text.trim());
    }
  }

  // ─── Hearing side ─────────────────────────────────────────────────────────

  Future<void> _toggleListen() async {
    if (_listening) {
      await _stt.stop();
      return;
    }
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      if (mounted) {
        CustomErrorUI.showSnackBar(context, 'Microphone permission is needed');
      }
      return;
    }
    if (!_sttReady) {
      _sttReady = await _stt.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted && _listening) {
            _finishListening();
          }
        },
        onError: (e) {
          if (mounted) {
            setState(() {
              _listening = false;
              _partial = '';
            });
          }
        },
      );
    }
    if (!_sttReady) {
      if (mounted) {
        CustomErrorUI.showSnackBar(
            context, 'Speech recognition is not available on this phone');
      }
      return;
    }
    setState(() {
      _listening = true;
      _partial = '';
    });
    await _stt.listen(
      localeId: _urdu ? 'ur_PK' : 'en_US',
      listenOptions: SpeechListenOptions(
          partialResults: true, listenMode: ListenMode.dictation),
      onResult: (r) {
        if (mounted) setState(() => _partial = r.recognizedWords);
      },
    );
  }

  void _finishListening() {
    final text = _partial;
    setState(() {
      _listening = false;
      _partial = '';
    });
    _add(text, false);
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
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Poppins',
                    color: titleColor)),
          ),
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Clear chat',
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
                'Hearing person: tap the mic and speak.\n'
                'Deaf person: sign to the camera or type.\n'
                'Each message appears here and is spoken aloud.',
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
            onTap: () => _speak(m.text));
      },
    );
  }

  Widget _bubble(String text, bool fromDeaf, bool isDark,
      {bool faded = false, VoidCallback? onTap}) {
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
                    hintText: 'Deaf person: type a message…',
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
                  tooltip: 'Sign with camera'),
            ],
          ),
          const SizedBox(height: 12),
          // Hearing side: language + mic
          Row(
            children: [
              _langChip('English', !_urdu, () => setState(() => _urdu = false)),
              const SizedBox(width: 8),
              _langChip('اردو', _urdu, () => setState(() => _urdu = true)),
              const Spacer(),
              GestureDetector(
                onTap: _toggleListen,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  decoration: BoxDecoration(
                    color: _listening ? AppColors.error : AppColors.primary,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded,
                          color: Colors.white, size: 22),
                      const SizedBox(width: 8),
                      Text(_listening ? 'Stop' : 'Hearing: Speak',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Poppins',
                              fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ],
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
