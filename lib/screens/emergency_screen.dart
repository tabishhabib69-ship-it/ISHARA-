import 'package:flutter/material.dart';

import '../data/emergency_phrases.dart';
import '../services/emergency_favorites_service.dart';
import '../services/voice_guide_service.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_error_ui.dart';
import '../widgets/emergency_widgets.dart';
import '../widgets/glass.dart';
import 'emergency_category_screen.dart';

/// Emergency Mode home: pick a category, or use a saved favorite phrase.
/// Fully offline: every phrase is built into the app.
class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  late final EmergencySpeaker _speaker;

  @override
  void initState() {
    super.initState();
    _speaker = EmergencySpeaker(onMessage: (m) {
      if (mounted) CustomErrorUI.showSnackBar(context, m, isError: false);
    });
    EmergencyFavoritesService.instance.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      VoiceGuideService.instance.speak(
          'Emergency mode. Choose a category: Medical Emergency, Accident, '
          'Police Assistance, Personal Safety, or General Help. '
          'Your saved favorite phrases are listed below the categories. '
          'Everything works without internet.');
    });
  }

  @override
  void dispose() {
    _speaker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : AppColors.darkBlue;
    final sub = isDark ? const Color(0xFFBFC6E0) : AppColors.textMedium;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: WarmBackdrop(
        child: SafeArea(
          bottom: false,
          child: ValueListenableBuilder<bool>(
            valueListenable: emergencyUrdu,
            builder: (context, urdu, _) => ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      icon: Icon(Icons.arrow_back_ios_new_rounded,
                          color: fg, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text('Emergency Mode',
                            style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                fontFamily: 'Poppins',
                                color: fg)),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                  child: Row(
                    children: [
                      const Icon(Icons.wifi_off_rounded,
                          size: 16, color: Color(0xFF6ED5E4)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                            'Works offline. Tap a category, then show or speak the phrase.',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontFamily: 'Poppins',
                                color: sub)),
                      ),
                    ],
                  ),
                ),
                const EmergencyLanguageToggle(),
                const SizedBox(height: 16),
                for (final c in emergencyCategories) _categoryCard(c, urdu),
                const SizedBox(height: 6),
                _numbersCard(isDark, fg, sub),
                const SizedBox(height: 22),
                _favorites(urdu, fg, sub),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryCard(EmergencyCategory c, bool urdu) {
    final fg = onEmergencyColor(c.color);
    return Semantics(
      button: true,
      label: '${c.en}. ${c.ur}. ${c.phrases.length} phrases.',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: c.color,
            borderRadius: BorderRadius.circular(24),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => EmergencyCategoryScreen(category: c)),
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 92),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: fg.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(c.icon, color: fg, size: 32),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.title(urdu),
                              textDirection:
                                  urdu ? TextDirection.rtl : TextDirection.ltr,
                              style: TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  fontFamily: 'Poppins',
                                  color: fg)),
                          const SizedBox(height: 2),
                          Text(c.title(!urdu),
                              textDirection:
                                  urdu ? TextDirection.ltr : TextDirection.rtl,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontFamily: 'Poppins',
                                  color: fg.withValues(alpha: 0.8))),
                        ],
                      ),
                    ),
                    Icon(Icons.arrow_forward_ios_rounded,
                        color: fg.withValues(alpha: 0.8), size: 20),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _numbersCard(bool isDark, Color fg, Color sub) {
    return Semantics(
      container: true,
      label: 'Common emergency numbers in Pakistan: Rescue 1122, '
          'Police 15, Edhi ambulance 115.',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: glassFill(isDark),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: glassRim(isDark)),
          ),
          child: Row(
            children: [
              const Icon(Icons.phone_in_talk_rounded,
                  color: Color(0xFFFF5A5F), size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Common emergency numbers (Pakistan)',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontFamily: 'Poppins',
                            color: sub)),
                    const SizedBox(height: 2),
                    Text('Rescue 1122  ·  Police 15  ·  Edhi 115',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'Poppins',
                            color: fg)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _favorites(bool urdu, Color fg, Color sub) {
    return AnimatedBuilder(
      animation: EmergencyFavoritesService.instance,
      builder: (context, _) {
        final found = [
          for (final id in EmergencyFavoritesService.instance.ids)
            if (findEmergencyPhrase(id) != null) findEmergencyPhrase(id)!,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Row(children: [
                const Icon(Icons.star_rounded,
                    color: Color(0xFFFFD166), size: 26),
                const SizedBox(width: 8),
                Text('My favorite phrases',
                    style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Poppins',
                        color: fg)),
              ]),
            ),
            const SizedBox(height: 12),
            if (found.isEmpty)
              Text(
                  'Tap the star on any phrase to keep it here for quick access.',
                  style: TextStyle(
                      fontSize: 14, fontFamily: 'Poppins', color: sub))
            else
              for (final f in found)
                EmergencyPhraseTile(
                  key: ValueKey('fav_${f.phrase.id}'),
                  phrase: f.phrase,
                  category: f.category,
                  urdu: urdu,
                  speaker: _speaker,
                ),
          ],
        );
      },
    );
  }
}
