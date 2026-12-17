import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import '../services/speech_controller.dart';
import '../services/text_to_sign_service.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_error_ui.dart';
import '../widgets/glass.dart';
import 'camera_translate_screen.dart';
import 'word_signs_tab.dart';

/// A message received from someone else (shared from WhatsApp, or typed/pasted
/// here), shown the way a Deaf user can read it: the text, a voice button, and
/// the signs for each word. Words without a sign are fingerspelled.
class IncomingMessageScreen extends StatefulWidget {
  const IncomingMessageScreen({super.key, this.initialText = ''});
  final String initialText;

  @override
  State<IncomingMessageScreen> createState() => _IncomingMessageScreenState();
}

class _IncomingMessageScreenState extends State<IncomingMessageScreen> {
  static const _service = TextToSignService();

  late final TextEditingController _text =
      TextEditingController(text: widget.initialText);
  late final SpeechController _speech = SpeechController(
    onMessage: (msg, {bool isError = true}) {
      if (mounted) CustomErrorUI.showSnackBar(context, msg, isError: isError);
    },
  );

  List<SignStep> _steps = const [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _speech.init();
    if (widget.initialText.trim().isNotEmpty) _showSigns();
  }

  @override
  void dispose() {
    _text.dispose();
    _speech.dispose();
    super.dispose();
  }

  Future<void> _showSigns() async {
    final msg = _text.text.trim();
    if (msg.isEmpty) {
      setState(() => _steps = const []);
      return;
    }
    setState(() => _loading = true);
    try {
      final steps = await _service.translate(msg);
      if (mounted) setState(() => _steps = steps);
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, 'Could not show signs: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// WhatsApp has no "share" for text messages, so the normal flow is:
  /// press-and-hold a message in WhatsApp -> Copy -> come here -> Paste.
  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      CustomErrorUI.showSnackBar(
          context, 'Nothing copied yet. In WhatsApp, press and hold a message and tap Copy.',
          isError: false);
      return;
    }
    _text.text = text;
    await _showSigns();
  }

  void _reply() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: WarmBackdrop(child: CameraTranslateScreen()),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: WarmBackdrop(
        child: SafeArea(
          child: Column(children: [
            _appBar(),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  _messageBox(),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      icon: const Icon(Icons.content_paste_rounded, size: 20),
                      label: const Text('Paste copied message',
                          style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
                      onPressed: _paste,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _actions(),
                  const SizedBox(height: 20),
                  if (_loading)
                    const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                  else if (_steps.isEmpty)
                    _empty()
                  else ...[
                    Text('In sign language',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textDark, fontFamily: 'Poppins')),
                    const SizedBox(height: 10),
                    for (final s in _steps) ...[SignStepCard(step: s), const SizedBox(height: 12)],
                  ],
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _appBar() => Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(children: [
          IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textDark, size: 20),
            onPressed: () => Navigator.maybePop(context),
          ),
          Flexible(child: Text('Incoming message',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textDark, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis, maxLines: 2)),
        ]),
      );

  Widget _messageBox() => Container(
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white12),
        ),
        child: TextField(
          controller: _text,
          minLines: 3,
          maxLines: 8,
          keyboardType: TextInputType.multiline,
          style: TextStyle(fontSize: 20, color: AppColors.textDark, height: 1.4, fontFamily: 'Poppins'),
          cursorColor: AppColors.primary,
          decoration: InputDecoration(
            hintText: tl('In WhatsApp: press and hold a message, tap Copy.\nThen tap "Paste copied message" below.'),
            hintStyle: TextStyle(color: AppColors.textLight, fontSize: 14, fontFamily: 'Poppins'),
            border: InputBorder.none,
            contentPadding: EdgeInsets.all(16),
          ),
        ),
      );

  Widget _actions() => ListenableBuilder(
        listenable: _speech,
        builder: (context, _) {
          final speaking = _speech.isSpeaking;
          return Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.button,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.sign_language_rounded, size: 20),
                label: const Text('Show signs', style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
                onPressed: _showSigns,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: speaking ? 'Stop' : 'Listen',
              icon: Icon(speaking ? Icons.stop_rounded : Icons.volume_up_rounded),
              onPressed: () => speaking ? _speech.stop() : _speech.speak(_text.text),
            ),
            const SizedBox(width: 4),
            IconButton.filledTonal(
              tooltip: tl('Reply with signs'),
              icon: const Icon(Icons.reply_rounded),
              onPressed: _reply,
            ),
          ]);
        },
      );

  Widget _empty() => Padding(
        padding: const EdgeInsets.all(24),
        child: Text('Copy a message in WhatsApp, then tap "Paste copied message".',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textLight.withValues(alpha: 0.9), fontFamily: 'Poppins')),
      );
}

/// One word of a message shown as a sign (animated hand, or fingerspelling).
/// Public so the chat can show the same cards.
class SignStepCard extends StatelessWidget {
  const SignStepCard({super.key, required this.step});
  final SignStep step;

  @override
  Widget build(BuildContext context) {
    final s = step;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: switch (s) {
        WordSignStep() => _wordBody(s),
        FingerSpellStep() => _spellBody(s),
      },
    );
  }

  Widget _wordBody(WordSignStep s) => Column(children: [
        Text(s.demo.title,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textDark, fontFamily: 'Poppins')),
        if (s.demo.subtitle != null)
          Text(s.demo.subtitle!,
              style: const TextStyle(fontSize: 13, color: AppColors.primary, fontFamily: 'Poppins')),
        const SizedBox(height: 10),
        SizedBox(height: 200, child: _LoopingDemo(demo: s.demo)),
      ]);

  Widget _spellBody(FingerSpellStep s) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(child: Text(s.text,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis, maxLines: 2)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(8)),
            child: const Text('spelled out',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.orange, fontFamily: 'Poppins')),
          ),
        ]),
        const SizedBox(height: 10),
        if (s.letters.isEmpty)
          Text('No sign available', style: TextStyle(color: AppColors.textLight, fontFamily: 'Poppins'))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final l in s.letters)
              Column(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(l.asset, width: 64, height: 64, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                            width: 64, height: 64, color: Colors.white10,
                            alignment: Alignment.center,
                            child: Text(l.char, style: TextStyle(fontSize: 24, color: AppColors.textDark)),
                          )),
                ),
                const SizedBox(height: 2),
                Text(l.char, style: TextStyle(fontSize: 12, color: AppColors.textMedium, fontFamily: 'Poppins')),
              ]),
          ]),
      ]);
}

/// Hand-skeleton demo of one word, looping.
class _LoopingDemo extends StatefulWidget {
  const _LoopingDemo({required this.demo});
  final WordDemo demo;
  @override
  State<_LoopingDemo> createState() => _LoopingDemoState();
}

class _LoopingDemoState extends State<_LoopingDemo> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.demo.frames.length;
    return Container(
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(16)),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => CustomPaint(
          size: Size.infinite,
          painter: HandSkeletonPainter(demo: widget.demo, t: _ctrl.value * (n - 1), isDark: true),
        ),
      ),
    );
  }
}
