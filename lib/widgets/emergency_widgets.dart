import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/emergency_phrases.dart';
import '../screens/emergency_card_screen.dart';
import '../services/emergency_favorites_service.dart';
import '../services/share_text_service.dart';
import '../services/speech_controller.dart';
import '../services/voice_guide_service.dart';
import '../theme/app_colors.dart';
import 'custom_error_ui.dart';
import 'glass.dart';
import 'whatsapp_send_sheet.dart';

/// Readable text colour on top of an emergency category colour.
Color onEmergencyColor(Color c) =>
    c.computeLuminance() > 0.4 ? const Color(0xFF10172A) : Colors.white;

/// Wraps the app's existing [SpeechController] (same voices, Urdu fallback) so
/// each phrase card can show "Speak" / "Stop" for its own phrase only.
class EmergencySpeaker extends ChangeNotifier {
  EmergencySpeaker({required void Function(String message) onMessage}) {
    _speech = SpeechController(
        onMessage: (m, {bool isError = false}) => onMessage(m))
      ..init()
      ..addListener(notifyListeners);
  }

  late final SpeechController _speech;
  String? _activeId;

  bool isSpeaking(String id) => _activeId == id && _speech.isSpeaking;

  Future<void> toggle(String id, String text) async {
    if (isSpeaking(id)) {
      await _speech.stop();
      _activeId = null;
      notifyListeners();
      return;
    }
    await _speech.stop();
    _activeId = id;
    notifyListeners();
    await _speech.speak(text);
  }

  Future<void> stop() => _speech.stop();

  @override
  void dispose() {
    _speech.removeListener(notifyListeners);
    _speech.silence();
    _speech.dispose();
    super.dispose();
  }
}

/// Copies [text] and confirms it on screen and (if on) by voice guidance.
Future<void> copyEmergencyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  CustomErrorUI.showSnackBar(context, 'Text copied', isError: false);
  VoiceGuideService.instance.speak('Text copied.');
}

/// Share: WhatsApp / Instagram (existing sheet) or any other app.
Future<void> showEmergencyShareSheet(BuildContext context, String text) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final fg = isDark ? Colors.white : AppColors.darkBlue;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B2236) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Share this phrase',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: fg,
                    fontFamily: 'Poppins')),
            const SizedBox(height: 14),
            _shareButton(
              label: 'WhatsApp or Instagram',
              icon: Icons.send_rounded,
              color: const Color(0xFF25D366),
              onTap: () {
                Navigator.pop(sheetContext);
                showWhatsAppSendSheet(context, text);
              },
            ),
            const SizedBox(height: 10),
            _shareButton(
              label: 'Other apps (SMS, email, ...)',
              icon: Icons.ios_share_rounded,
              color: AppColors.button,
              onTap: () async {
                Navigator.pop(sheetContext);
                final ok = await ShareTextService.shareWithChooser(text);
                if (!ok && context.mounted) {
                  CustomErrorUI.showSnackBar(
                      context, 'Could not open the share menu.');
                }
              },
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _shareButton(
    {required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap}) {
  return SizedBox(
    width: double.infinity,
    height: 56,
    child: ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      icon: Icon(icon),
      label: Text(label,
          style: const TextStyle(
              fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
      onPressed: onTap,
    ),
  );
}

/// English / Urdu switch for Emergency Mode.
class EmergencyLanguageToggle extends StatelessWidget {
  const EmergencyLanguageToggle({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: emergencyUrdu,
      builder: (context, urdu, _) {
        Widget seg(String label, bool selected, bool value, String semantic) {
          return Expanded(
            child: Semantics(
              button: true,
              selected: selected,
              label: semantic,
              child: ExcludeSemantics(
                child: GestureDetector(
                  onTap: () => emergencyUrdu.value = value,
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? AppColors.button : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'Poppins',
                            color: selected
                                ? Colors.white
                                : const Color(0xFFBFC6E0))),
                  ),
                ),
              ),
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFF141B2E).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: const Color(0xFFF4F5FF).withValues(alpha: 0.15)),
          ),
          child: Row(children: [
            seg('English', !urdu, false, 'Show phrases in English'),
            seg('اردو', urdu, true, 'Show phrases in Urdu'),
          ]),
        );
      },
    );
  }
}

/// One phrase: large text, a big Speak button, and Copy / Share / Full screen /
/// Favorite buttons. Used by the category screen and the favorites list.
class EmergencyPhraseTile extends StatelessWidget {
  const EmergencyPhraseTile({
    super.key,
    required this.phrase,
    required this.category,
    required this.urdu,
    required this.speaker,
  });

  final EmergencyPhrase phrase;
  final EmergencyCategory category;
  final bool urdu;
  final EmergencySpeaker speaker;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : AppColors.darkBlue;
    final sub = isDark ? const Color(0xFFBFC6E0) : AppColors.textMedium;
    final text = phrase.text(urdu);
    final color = category.color;

    return Semantics(
      container: true,
      label: '${phrase.en}. ${phrase.ur}',
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: glassFill(isDark),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color.withValues(alpha: 0.55), width: 1.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Text(
                text,
                textDirection: urdu ? TextDirection.rtl : TextDirection.ltr,
                style: TextStyle(
                    fontSize: 24,
                    height: urdu ? 1.7 : 1.3,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Poppins',
                    color: fg),
              ),
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: Text(
                phrase.other(urdu),
                textDirection: urdu ? TextDirection.ltr : TextDirection.rtl,
                style: TextStyle(
                    fontSize: 15,
                    height: urdu ? 1.4 : 1.6,
                    fontFamily: 'Poppins',
                    color: sub),
              ),
            ),
            const SizedBox(height: 14),
            AnimatedBuilder(
              animation: speaker,
              builder: (context, _) {
                final speaking = speaker.isSpeaking(phrase.id);
                return _BigButton(
                  label: speaking ? 'Stop' : 'Speak',
                  icon: speaking
                      ? Icons.stop_circle_rounded
                      : Icons.volume_up_rounded,
                  color: color,
                  semantic: speaking
                      ? 'Stop speaking'
                      : 'Speak aloud: ${phrase.en}',
                  onTap: () => speaker.toggle(phrase.id, text),
                );
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _SmallAction(
                    icon: Icons.copy_rounded,
                    label: 'Copy',
                    semantic: 'Copy text',
                    onTap: () => copyEmergencyText(context, text),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SmallAction(
                    icon: Icons.share_rounded,
                    label: 'Share',
                    semantic: 'Share text',
                    onTap: () => showEmergencyShareSheet(context, text),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SmallAction(
                    icon: Icons.fullscreen_rounded,
                    label: 'Full screen',
                    semantic: 'Show full screen card',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => EmergencyCardScreen(
                              phrase: phrase, category: category)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AnimatedBuilder(
                    animation: EmergencyFavoritesService.instance,
                    builder: (context, _) {
                      final fav =
                          EmergencyFavoritesService.instance.isFavorite(phrase.id);
                      return _SmallAction(
                        icon: fav
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        label: fav ? 'Saved' : 'Save',
                        semantic: fav
                            ? 'Remove from favorites'
                            : 'Add to favorites',
                        highlight: fav ? const Color(0xFFFFD166) : null,
                        onTap: () async {
                          final nowFav = await EmergencyFavoritesService
                              .instance
                              .toggle(phrase.id);
                          VoiceGuideService.instance.speak(
                              nowFav ? 'Added to favorites.' : 'Removed from favorites.');
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton(
      {required this.label,
      required this.icon,
      required this.color,
      required this.semantic,
      required this.onTap});
  final String label;
  final IconData icon;
  final Color color;
  final String semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = onEmergencyColor(color);
    return Semantics(
      button: true,
      label: semantic,
      child: ExcludeSemantics(
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: SizedBox(
              height: 60,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: fg, size: 30),
                  const SizedBox(width: 10),
                  Text(label,
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Poppins',
                          color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction(
      {required this.icon,
      required this.label,
      required this.semantic,
      required this.onTap,
      this.highlight});
  final IconData icon;
  final String label;
  final String semantic;
  final VoidCallback onTap;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    final color = highlight ?? const Color(0xFFF4F5FF);
    return Semantics(
      button: true,
      label: semantic,
      child: ExcludeSemantics(
        child: Material(
          color: const Color(0xFF141B2E).withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              height: 58,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: (highlight ?? Colors.white).withValues(alpha: 0.22)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: color, size: 24),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'Poppins',
                            color: color)),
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
