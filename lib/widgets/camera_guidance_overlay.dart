import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';

import '../services/camera_guidance.dart';

/// Live guidance chip for camera screens: green when conditions are suitable,
/// amber with a message when they are not. The user can dismiss the message;
/// a small status dot stays so the state is still visible (tap it to reopen).
class CameraGuidanceOverlay extends StatefulWidget {
  final CameraGuidanceController controller;
  const CameraGuidanceOverlay({super.key, required this.controller});

  @override
  State<CameraGuidanceOverlay> createState() => _CameraGuidanceOverlayState();
}

class _CameraGuidanceOverlayState extends State<CameraGuidanceOverlay> {
  static const _green = Color(0xFF2E9E5B);
  static const _amber = Color(0xFFE0A100);
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GuidanceState>(
      valueListenable: widget.controller.state,
      builder: (context, s, _) {
        if (!s.ready) return const SizedBox.shrink();
        final color = s.good ? _green : _amber;
        final text = s.good ? 'Camera conditions are good' : s.issue!.message;
        if (_dismissed) {
          return Semantics(
            button: true,
            label: 'Show camera guidance. ${s.good ? 'Conditions are good' : text}',
            child: GestureDetector(
              onTap: () => setState(() => _dismissed = false),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
              ),
            ),
          );
        }
        return Semantics(
          liveRegion: true,
          label: 'Camera guidance: $text',
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color, width: 1.5),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(s.good ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                  color: color, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(text,
                    style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.w600,
                        fontSize: 12)),
              ),
              IconButton(
                tooltip: tl('Dismiss guidance'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 16),
                onPressed: () => setState(() => _dismissed = true),
              ),
            ]),
          ),
        );
      },
    );
  }
}
