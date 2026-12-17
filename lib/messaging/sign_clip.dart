import 'dart:convert';

import 'package:flutter/material.dart';

import '../screens/word_signs_tab.dart';
import '../theme/app_colors.dart';

/// A short recording of hand movement: per frame, up to two hands of 21
/// points each (x, y as fractions of the camera image) or null when that hand
/// is not visible.
///
/// It is sent in chat as a small JSON string (no video upload needed, and no
/// face is stored) and played back with the same hand drawing as the Learn
/// screens. A string is used because Firestore does not allow nested arrays.
class SignClip {
  /// Image height divided by width, so the hand keeps its real shape.
  final double aspect;
  final List<List<List<Offset>?>> frames;
  const SignClip(this.aspect, this.frames);

  static const maxFrames = 50; // ~5 s at 10 frames per second
  static const frameMs = 100;
  static const messageText = '✋ Sign message';

  String encode() => jsonEncode({
        'v': 1,
        'a': double.parse(aspect.toStringAsFixed(3)),
        'f': [
          for (final fr in frames)
            [
              for (final h in fr)
                h == null
                    ? null
                    : [
                        for (final p in h) ...[
                          (p.dx * 1000).round(),
                          (p.dy * 1000).round()
                        ]
                      ]
            ]
        ],
      });

  /// Null if [data] is not a valid clip.
  static SignClip? decode(String? data) {
    if (data == null || data.isEmpty) return null;
    try {
      final m = jsonDecode(data) as Map<String, dynamic>;
      final aspect = (m['a'] as num).toDouble();
      final frames = <List<List<Offset>?>>[];
      for (final fr in m['f'] as List) {
        final slots = <List<Offset>?>[];
        for (final h in fr as List) {
          if (h == null) {
            slots.add(null);
            continue;
          }
          final l = h as List;
          if (l.length != 42) return null;
          slots.add([
            for (var i = 0; i < 42; i += 2)
              Offset((l[i] as num) / 1000, (l[i + 1] as num) / 1000)
          ]);
        }
        while (slots.length < 2) {
          slots.add(null);
        }
        frames.add(slots);
      }
      if (frames.isEmpty || aspect <= 0) return null;
      return SignClip(aspect, frames);
    } catch (_) {
      return null;
    }
  }

  WordDemo toDemo() => WordDemo(
        'clip',
        'clip',
        [
          for (final fr in frames)
            [
              for (final h in fr)
                h == null
                    ? null
                    : [for (final p in h) Offset(p.dx, p.dy * aspect)]
            ]
        ],
        null,
      );
}

/// Plays a [SignClip] in a loop as an animated hand.
class SignClipPlayer extends StatefulWidget {
  /// Encoded clip ([SignClip.encode]) or an already decoded one.
  final String? data;
  final SignClip? clip;
  final double size;
  const SignClipPlayer({super.key, this.data, this.clip, this.size = 220});

  @override
  State<SignClipPlayer> createState() => _SignClipPlayerState();
}

class _SignClipPlayerState extends State<SignClipPlayer>
    with SingleTickerProviderStateMixin {
  SignClip? _clip;
  WordDemo? _demo;
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _clip = widget.clip ?? SignClip.decode(widget.data);
    _demo = _clip?.toDemo();
    final n = _clip?.frames.length ?? 1;
    _c = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: n * SignClip.frameMs + 500));
    if (_demo != null) _c.repeat();
    // Repaint at ~15 fps instead of every 60 fps vsync tick (data is 10 fps).
    _c.addListener(() {
      final v = (_c.value * _steps).floor() / _steps;
      if (v != _stepped.value) _stepped.value = v;
    });
  }

  static const _steps = 60;
  final ValueNotifier<double> _stepped = ValueNotifier<double>(0);

  @override
  void dispose() {
    _stepped.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final demo = _demo;
    final clip = _clip;
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: AppColors.midnight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: demo == null || clip == null
          ? const Center(
              child: Text('Could not play this sign',
                  style: TextStyle(color: Colors.white70, fontSize: 12)))
          : GestureDetector(
              onTap: () => _c.forward(from: 0).then((_) => _c.repeat()),
              child: RepaintBoundary(
                child: AnimatedBuilder(
                animation: _stepped,
                builder: (_, __) {
                  // Hold the last frame briefly before looping.
                  final n = clip.frames.length;
                  final active = n * SignClip.frameMs;
                  final ms = _stepped.value * _c.duration!.inMilliseconds;
                  final t = (ms / SignClip.frameMs).clamp(0, n - 1).toDouble();
                  return CustomPaint(
                    size: Size.square(widget.size),
                    painter: HandSkeletonPainter(
                        demo: demo, t: ms > active ? (n - 1).toDouble() : t,
                        isDark: true, thin: true),
                  );
                },
              ),
              ),
            ),
    );
  }
}
