import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../services/speech_controller.dart';
import '../theme/app_colors.dart';
import 'glass.dart';

/// Unified output card: the signed text in an EDITABLE box (read it, edit it,
/// or type your own), with Speak / Pause / Resume, Stop and Save, plus an
/// optional "Send to chat" button (conversation pick mode).
class TranslationOutputCard extends StatelessWidget {
  const TranslationOutputCard({
    super.key,
    required this.isDark,
    required this.controller,
    required this.speech,
    required this.confidence,
    required this.languageName,
    required this.isSaved,
    required this.pickMode,
    required this.onChanged,
    required this.onCopy,
    required this.onClear,
    required this.onSave,
    required this.onSendToChat,
    required this.onWhatsApp,
    required this.onMakeSentence,
    required this.onUndoSentence,
    required this.sentenceBusy,
    this.onSendToContact,
  });

  final bool isDark;
  final TextEditingController controller;
  final SpeechController speech;
  final double confidence;
  final String languageName;
  final bool isSaved;
  final bool pickMode;
  final VoidCallback onChanged;
  final VoidCallback onCopy;
  final VoidCallback onClear;
  final VoidCallback onSave;
  final VoidCallback onSendToChat;
  final VoidCallback onWhatsApp;
  final VoidCallback onMakeSentence;

  /// null = nothing to undo (button hidden).
  final VoidCallback? onUndoSentence;
  final bool sentenceBusy;

  /// Optional: share the text with an Ishara connection (hidden when null).
  final VoidCallback? onSendToContact;

  @override
  Widget build(BuildContext context) {
    final hasText = controller.text.trim().isNotEmpty;
    final innerBg = isDark ? const Color(0xFF10172A) : AppColors.background;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: glassFill(isDark),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04), blurRadius: 20, offset: const Offset(0, 8))],
        border: Border.all(color: isDark ? Colors.white12 : AppColors.background, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── Header ──
        Row(children: [
          Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppColors.iconBg, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.translate_rounded, color: AppColors.primary, size: 18)),
          const SizedBox(width: 10),
          Text('Translation', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppColors.darkBlue, fontFamily: 'Poppins')),
          const Spacer(),
          if (hasText) ...[
            IconButton(
                icon: Icon(Icons.copy_rounded, size: 18, color: AppColors.textLight),
                tooltip: tl('Copy'),
                onPressed: onCopy,
                constraints: const BoxConstraints(), padding: const EdgeInsets.all(6)),
            const SizedBox(width: 4),
            IconButton(
                icon: Icon(Icons.clear_rounded, size: 18, color: AppColors.textLight),
                tooltip: tl('Clear'),
                onPressed: onClear,
                constraints: const BoxConstraints(), padding: const EdgeInsets.all(6)),
          ],
        ]),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: Color(0xFF293044))),

        // ── Editable output box — signs auto-fill here; user can also type ──
        Container(
          decoration: BoxDecoration(
            color: innerBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isDark ? Colors.white10 : const Color(0xFF293044)),
          ),
          child: TextField(
            controller: controller,
            minLines: 2,
            maxLines: 6,
            textAlignVertical: TextAlignVertical.top,
            keyboardType: TextInputType.multiline,
            scrollPhysics: const BouncingScrollPhysics(),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: isDark ? Colors.white : AppColors.textDark, height: 1.4, fontFamily: 'Poppins', letterSpacing: 1),
            cursorColor: AppColors.primary,
            decoration: InputDecoration(
              hintText: tl('Sign to build text — or type here — then tap Speak'),
              hintStyle: TextStyle(color: isDark ? Colors.white38 : AppColors.textLight.withValues(alpha: 0.7), fontSize: 14, fontWeight: FontWeight.w500, fontFamily: 'Poppins', letterSpacing: 0),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
            onChanged: (_) => onChanged(),
          ),
        ),

        // ── Confidence + active model ──
        if (confidence > 0) ...[
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(children: [
              const Icon(Icons.check_circle_outline_rounded, size: 13, color: AppColors.success), const SizedBox(width: 4),
              Text('Confidence: ${(confidence * 100).toInt()}%', style: const TextStyle(color: AppColors.success, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
            ]),
            Flexible(child: Text('$languageName Model',
                style: TextStyle(color: AppColors.textLight.withValues(alpha: 0.7), fontSize: 11, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis, maxLines: 2)),
          ]),
        ],

        const SizedBox(height: 12),
        // ── Words → proper sentence ──
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(color: AppColors.primary.withValues(alpha: 0.5)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: sentenceBusy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_fix_high_rounded, size: 18),
              label: Text(sentenceBusy ? 'Making sentence…' : 'Make sentence',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, fontFamily: 'Poppins')),
              onPressed: sentenceBusy ? null : onMakeSentence,
            ),
          ),
          if (onUndoSentence != null) ...[
            const SizedBox(width: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textLight,
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.undo_rounded, size: 18),
              label: const Text('Undo', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, fontFamily: 'Poppins')),
              onPressed: onUndoSentence,
            ),
          ],
        ]),
        const SizedBox(height: 14),
        // Speech controls rebuild on their own when speech state changes.
        ListenableBuilder(
          listenable: speech,
          builder: (context, _) => _speechControls(),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 3,
            ),
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Send on WhatsApp',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
            onPressed: onWhatsApp,
          ),
        ),
        if (onSendToContact != null && !pickMode) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.button,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 3,
              ),
              icon: const Icon(Icons.chat_rounded, size: 18),
              label: const Text('Send to an Ishara connection',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
              onPressed: onSendToContact,
            ),
          ),
        ],
        if (pickMode) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Send to chat',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
              onPressed: onSendToChat,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(children: [
          Icon(Icons.info_outline_rounded, size: 13, color: AppColors.textLight.withValues(alpha: 0.7)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Speaks aloud — auto-detects English & Urdu, works offline too.',
              style: TextStyle(color: AppColors.textLight.withValues(alpha: 0.8), fontSize: 11, fontFamily: 'Poppins'),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _speechControls() {
    final isSpeaking = speech.isSpeaking;
    final isPaused = speech.isPaused;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // ── Speed selector ──
      Row(children: [
        Flexible(child: Text('Speed:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'Poppins', color: isDark ? Colors.white60 : AppColors.textLight), overflow: TextOverflow.ellipsis, maxLines: 2)),
        const SizedBox(width: 8),
        for (final option in [('Slow', 0.38), ('Normal', 0.52), ('Fast', 0.75)]) ...[
          GestureDetector(
            onTap: () => speech.setRate(option.$2),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: speech.rate == option.$2
                    ? AppColors.primary
                    : (isDark ? Colors.white10 : const Color(0xFF293044)),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                option.$1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Poppins',
                  color: speech.rate == option.$2 ? Colors.white : (isDark ? Colors.white70 : AppColors.primary),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ]),
      const SizedBox(height: 12),
      // ── Actions: Speak/Pause/Resume + Stop + Save ──
      Row(children: [
        // Speak → Pause (when playing) → Resume (when paused)
        Expanded(
          flex: 2,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: isPaused
                  ? const Color(0xFF059669)   // green = resume
                  : isSpeaking
                      ? const Color(0xFFF59E0B) // amber = pause
                      : AppColors.primary,      // blue = speak
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 3,
            ),
            icon: Icon(
              isPaused ? Icons.play_arrow_rounded
                  : isSpeaking ? Icons.pause_rounded
                      : Icons.volume_up_rounded,
              size: 20,
            ),
            label: Text(
              isPaused ? 'Resume' : isSpeaking ? 'Pause' : 'Speak',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Poppins'),
            ),
            onPressed: () => speech.speak(controller.text),
          ),
        ),
        // Stop button — visible only when speaking or paused
        if (isSpeaking || isPaused) ...[
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 3,
            ),
            onPressed: speech.stop,
            child: const Icon(Icons.stop_rounded, size: 20),
          ),
        ],
        const SizedBox(width: 8),
        Expanded(
          flex: 1,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: isSaved ? AppColors.success : AppColors.primary,
              side: BorderSide(color: (isSaved ? AppColors.success : AppColors.primary).withValues(alpha: 0.5)),
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            icon: Icon(isSaved ? Icons.check_circle_rounded : Icons.save_rounded, size: 18),
            label: Text(isSaved ? 'Saved' : 'Save',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, fontFamily: 'Poppins')),
            onPressed: onSave,
          ),
        ),
      ]),
    ]);
  }
}
