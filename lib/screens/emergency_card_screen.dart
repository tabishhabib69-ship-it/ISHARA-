import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/emergency_phrases.dart';
import '../services/voice_guide_service.dart';
import '../widgets/custom_error_ui.dart';
import '../widgets/emergency_widgets.dart';

/// Full-screen "show this to someone" card: very large text on a solid,
/// high-contrast background, with the sentence also available aloud.
class EmergencyCardScreen extends StatefulWidget {
  const EmergencyCardScreen(
      {super.key, required this.phrase, required this.category});
  final EmergencyPhrase phrase;
  final EmergencyCategory category;

  @override
  State<EmergencyCardScreen> createState() => _EmergencyCardScreenState();
}

class _EmergencyCardScreenState extends State<EmergencyCardScreen> {
  late final EmergencySpeaker _speaker;
  late bool _urdu = emergencyUrdu.value;

  @override
  void initState() {
    super.initState();
    _speaker = EmergencySpeaker(onMessage: (m) {
      if (mounted) CustomErrorUI.showSnackBar(context, m, isError: false);
    });
    // Hide the status/navigation bars so the card fills the whole screen.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      VoiceGuideService.instance.speak(
          'Full screen card. ${widget.phrase.en}. Tap the close button to go back.');
    });
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _speaker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.category.color;
    final fg = onEmergencyColor(bg);
    final text = widget.phrase.text(_urdu);
    final other = widget.phrase.other(_urdu);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            children: [
              Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Close full screen card',
                    child: IconButton(
                      iconSize: 34,
                      tooltip: 'Close',
                      icon: Icon(Icons.close_rounded, color: fg),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const Spacer(),
                  Icon(widget.category.icon, color: fg, size: 30),
                  const SizedBox(width: 8),
                  Text(widget.category.title(_urdu),
                      textDirection:
                          _urdu ? TextDirection.rtl : TextDirection.ltr,
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'Poppins',
                          color: fg)),
                ],
              ),
              const SizedBox(height: 6),
              // Tells the reader why they are looking at a phone.
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _urdu
                      ? 'میں سماعت سے محروم ہوں۔ براہِ کرم یہ پڑھیں۔'
                      : 'I am Deaf. Please read this.',
                  textAlign: TextAlign.center,
                  textDirection: _urdu ? TextDirection.rtl : TextDirection.ltr,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Poppins',
                      color: fg),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Semantics(
                      liveRegion: true,
                      label: '${widget.phrase.en}. ${widget.phrase.ur}',
                      child: ExcludeSemantics(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(text,
                                textAlign: TextAlign.center,
                                textDirection: _urdu
                                    ? TextDirection.rtl
                                    : TextDirection.ltr,
                                style: TextStyle(
                                    fontSize: 42,
                                    height: _urdu ? 1.7 : 1.25,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'Poppins',
                                    color: fg)),
                            const SizedBox(height: 22),
                            Text(other,
                                textAlign: TextAlign.center,
                                textDirection: _urdu
                                    ? TextDirection.ltr
                                    : TextDirection.rtl,
                                style: TextStyle(
                                    fontSize: 20,
                                    height: _urdu ? 1.4 : 1.7,
                                    fontFamily: 'Poppins',
                                    color: fg.withValues(alpha: 0.85))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _cardButton(
                      fg: fg,
                      bg: bg,
                      icon: Icons.translate_rounded,
                      label: _urdu ? 'English' : 'اردو',
                      semantic: _urdu ? 'Show in English' : 'Show in Urdu',
                      onTap: () => setState(() => _urdu = !_urdu),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: AnimatedBuilder(
                      animation: _speaker,
                      builder: (context, _) {
                        final speaking =
                            _speaker.isSpeaking(widget.phrase.id);
                        return _cardButton(
                          fg: fg,
                          bg: bg,
                          filled: true,
                          icon: speaking
                              ? Icons.stop_circle_rounded
                              : Icons.volume_up_rounded,
                          label: speaking ? 'Stop' : 'Speak',
                          semantic:
                              speaking ? 'Stop speaking' : 'Speak this phrase',
                          onTap: () =>
                              _speaker.toggle(widget.phrase.id, text),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cardButton({
    required Color fg,
    required Color bg,
    required IconData icon,
    required String label,
    required String semantic,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return Semantics(
      button: true,
      label: semantic,
      child: ExcludeSemantics(
        child: Material(
          // Filled button inverts the card colours so it stands out.
          color: filled ? fg : fg.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: SizedBox(
              height: 64,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: filled ? bg : fg, size: 26),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'Poppins',
                              color: filled ? bg : fg)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
