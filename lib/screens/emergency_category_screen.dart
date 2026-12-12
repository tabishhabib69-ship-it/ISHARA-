import 'package:flutter/material.dart';

import '../data/emergency_phrases.dart';
import '../services/emergency_favorites_service.dart';
import '../services/voice_guide_service.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_error_ui.dart';
import '../widgets/emergency_widgets.dart';
import '../widgets/glass.dart';

/// All phrases of one emergency category.
class EmergencyCategoryScreen extends StatefulWidget {
  const EmergencyCategoryScreen({super.key, required this.category});
  final EmergencyCategory category;

  @override
  State<EmergencyCategoryScreen> createState() =>
      _EmergencyCategoryScreenState();
}

class _EmergencyCategoryScreenState extends State<EmergencyCategoryScreen> {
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
          '${widget.category.en}. ${widget.category.phrases.length} phrases. '
          'Each phrase has Speak, Copy, Share, Full screen and Save buttons.');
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
    final c = widget.category;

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
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                          color: c.color.withValues(alpha: 0.2),
                          shape: BoxShape.circle),
                      child: Icon(c.icon, color: c.color, size: 26),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(c.title(urdu),
                            textDirection:
                                urdu ? TextDirection.rtl : TextDirection.ltr,
                            style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                fontFamily: 'Poppins',
                                color: fg)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const EmergencyLanguageToggle(),
                const SizedBox(height: 16),
                for (final p in c.phrases)
                  EmergencyPhraseTile(
                    key: ValueKey(p.id),
                    phrase: p,
                    category: c,
                    urdu: urdu,
                    speaker: _speaker,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
