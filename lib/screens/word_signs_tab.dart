import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../services/word_labels.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';

/// One recorded example of a word: per frame, a list of hands
/// (21 [x, y] points each, or null when that hand is not visible),
/// plus optional lip points used as a face reference.
class WordDemo {
  final String key;
  final String word;
  final List<List<List<Offset>?>> frames;
  final List<List<Offset>>? lips;
  WordDemo(this.key, this.word, this.frames, this.lips);

  /// Name shown to the user: Urdu for PSL words, English for ASL words.
  String get title => WordLabels.display(key, word);

  /// English gloss under an Urdu title (null when the title is English).
  String? get subtitle =>
      key == 'pslw' && WordLabels.urdu(word) != null ? prettyWord(word) : null;
}

/// Loads and caches assets/word_signs/<key>.json (key = aslw | pslw).
class WordDemoStore {
  static final Map<String, Map<String, WordDemo>> _cache = {};

  static Future<Map<String, WordDemo>> load(String key) async {
    final cached = _cache[key];
    if (cached != null) return cached;
    final raw = await rootBundle.loadString('assets/word_signs/$key.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final words = data['words'] as Map<String, dynamic>;
    // Points are normalised to the source video's width and height, so y is
    // rescaled to make hands look the right shape: the ASL clips are 3:4
    // portrait phone videos, the PSL clips 16:9 landscape webcam videos.
    final yScale = key == 'aslw' ? 4 / 3 : 9 / 16;
    List<Offset> pts(dynamic l) => [
          for (final p in l as List)
            Offset((p[0] as num).toDouble(), (p[1] as num).toDouble() * yScale)
        ];
    final out = <String, WordDemo>{};
    for (final e in words.entries) {
      if (!WordLabels.isShown(key, e.key)) continue;
      final w = e.value as Map<String, dynamic>;
      final frames = [
        for (final f in w['frames'] as List)
          [for (final h in f as List) h == null ? null : pts(h)]
      ];
      final lips = w['lips'] == null
          ? null
          : [for (final l in w['lips'] as List) pts(l)];
      out[e.key] = WordDemo(key, e.key, frames, lips);
    }
    final sorted = Map.fromEntries(
        out.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
    _cache[key] = sorted;
    return sorted;
  }
}

/// Optional real sign GIFs: assets/word_media/<key>/<word>.(gif|webp|png).
/// When a file exists it is shown instead of the hand drawing.
class WordMedia {
  static Set<String>? _assets;

  static Future<String?> find(String key, String word) async {
    try {
      _assets ??= (await AssetManifest.loadFromAssetBundle(rootBundle))
          .listAssets()
          .where((a) => a.startsWith('assets/word_media/'))
          .toSet();
    } catch (_) {
      return null;
    }
    for (final ext in const ['gif', 'webp', 'png']) {
      final path = 'assets/word_media/$key/$word.$ext';
      if (_assets!.contains(path)) return path;
    }
    return null;
  }
}

/// English name of a dataset label ("thankyou" → "Thank you").
String prettyWord(String w) => WordLabels.english(w);

/// "Words" tab of the Learn screen: every word the app can recognise,
/// each with an animated demo of the sign.
class WordSignsTab extends StatefulWidget {
  final bool isPsl;
  final bool isDark;
  const WordSignsTab({super.key, required this.isPsl, required this.isDark});

  @override
  State<WordSignsTab> createState() => _WordSignsTabState();
}

class _WordSignsTabState extends State<WordSignsTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final key = widget.isPsl ? 'pslw' : 'aslw';
    final isDark = widget.isDark;
    return FutureBuilder<Map<String, WordDemo>>(
      key: ValueKey(key),
      future: WordDemoStore.load(key),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snap.data!.values.toList();
        final q = _query.trim().toLowerCase();
        final items = q.isEmpty
            ? all
            : all
                .where((d) =>
                    prettyWord(d.word).toLowerCase().contains(q) ||
                    d.title.contains(q))
                .toList();
        return CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(
                  widget.isPsl
                      ? '${all.length} PSL words · tap a word to see its sign'
                      : '${all.length} ASL words · tap a word to see its sign',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 12,
                    color: isDark ? Colors.white60 : AppColors.textLight,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: TextStyle(
                      color: isDark ? Colors.white : AppColors.textDark),
                  decoration: InputDecoration(
                    hintText: 'Search a word',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.86,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => _WordCard(
                    demo: items[i],
                    isDark: isDark,
                    onTap: () => showWordSignDialog(context, items[i], isDark),
                  ),
                  childCount: items.length,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _WordCard extends StatelessWidget {
  final WordDemo demo;
  final bool isDark;
  final VoidCallback onTap;
  const _WordCard(
      {required this.demo, required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Middle frame as a still preview, so the grid stays cheap.
    final mid = demo.frames.length ~/ 2;
    return Material(
      color: glassFill(isDark),
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : AppColors.primary.withValues(alpha: 0.10),
            ),
          ),
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              Expanded(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: HandSkeletonPainter(
                    demo: demo,
                    t: mid.toDouble(),
                    isDark: isDark,
                    thin: true,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                demo.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: isDark ? Colors.white : AppColors.textDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showWordSignDialog(
    BuildContext context, WordDemo demo, bool isDark) {
  return showDialog(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (_) => _WordSignDialog(demo: demo, isDark: isDark),
  );
}

class _WordSignDialog extends StatefulWidget {
  final WordDemo demo;
  final bool isDark;
  const _WordSignDialog({required this.demo, required this.isDark});

  @override
  State<_WordSignDialog> createState() => _WordSignDialogState();
}

class _WordSignDialogState extends State<_WordSignDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  final FlutterTts _tts = FlutterTts();
  bool _slow = false;
  String? _media;

  @override
  void initState() {
    super.initState();
    WordMedia.find(widget.demo.key, widget.demo.word).then((p) {
      if (mounted && p != null) setState(() => _media = p);
    });
    _ctrl = AnimationController(vsync: this, duration: _duration)..repeat();
  }

  Duration get _duration => Duration(milliseconds: _slow ? 3600 : 1800);

  @override
  void dispose() {
    _ctrl.dispose();
    _tts.stop();
    super.dispose();
  }

  /// Urdu voice for PSL words (falls back to English if not installed).
  Future<void> _speak() async {
    final urdu = widget.demo.subtitle != null;
    if (urdu) {
      final ok = await _tts.isLanguageAvailable('ur-PK');
      if (ok == true) {
        await _tts.setLanguage('ur-PK');
        await _tts.speak(widget.demo.title);
        return;
      }
    }
    await _tts.setLanguage('en-US');
    await _tts.speak(prettyWord(widget.demo.word));
  }

  void _toggleSpeed() {
    setState(() => _slow = !_slow);
    _ctrl
      ..duration = _duration
      ..repeat();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final n = widget.demo.frames.length;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            decoration: BoxDecoration(
              color: (isDark ? AppColors.surfaceDark : Colors.white)
                  .withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                  color: Colors.white.withValues(alpha: isDark ? 0.10 : 0.6)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.demo.title,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w800,
                    fontSize: 24,
                    color: isDark ? Colors.white : AppColors.textDark,
                  ),
                ),
                if (widget.demo.subtitle != null)
                  Text(
                    widget.demo.subtitle!,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: AppColors.primary,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  'Copy the movement in front of the camera',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 12,
                    color: isDark ? Colors.white60 : AppColors.textLight,
                  ),
                ),
                const SizedBox(height: 14),
                AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.25)
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: _media != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Image.asset(_media!, fit: BoxFit.contain),
                          )
                        : AnimatedBuilder(
                            animation: _ctrl,
                            builder: (_, __) => CustomPaint(
                              size: Size.infinite,
                              painter: HandSkeletonPainter(
                                demo: widget.demo,
                                t: _ctrl.value * (n - 1),
                                isDark: isDark,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _toggleSpeed,
                        icon: Icon(_slow
                            ? Icons.speed_rounded
                            : Icons.slow_motion_video_rounded),
                        label: Text(_slow ? 'Normal' : 'Slow'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _speak,
                        icon: const Icon(Icons.volume_up_rounded),
                        label: const Text('Speak'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws the hands (and lips, if present) of [demo] at fractional frame [t],
/// interpolating between neighbouring frames. All frames share one fit so
/// the motion stays in place instead of being re-centred every frame.
class HandSkeletonPainter extends CustomPainter {
  final WordDemo demo;
  final double t;
  final bool isDark;
  final bool thin;
  HandSkeletonPainter({
    required this.demo,
    required this.t,
    required this.isDark,
    this.thin = false,
  });

  static const _bones = [
    [0, 1],
    [1, 2],
    [2, 3],
    [3, 4],
    [0, 5],
    [5, 6],
    [6, 7],
    [7, 8],
    [5, 9],
    [9, 10],
    [10, 11],
    [11, 12],
    [9, 13],
    [13, 14],
    [14, 15],
    [15, 16],
    [13, 17],
    [0, 17],
    [17, 18],
    [18, 19],
    [19, 20],
  ];

  static final Map<WordDemo, Rect> _bounds = {};

  Rect _fit() => _bounds.putIfAbsent(demo, () {
        double x0 = double.infinity, y0 = double.infinity;
        double x1 = -double.infinity, y1 = -double.infinity;
        void add(Offset p) {
          if (p.dx < x0) x0 = p.dx;
          if (p.dy < y0) y0 = p.dy;
          if (p.dx > x1) x1 = p.dx;
          if (p.dy > y1) y1 = p.dy;
        }

        for (final f in demo.frames) {
          for (final h in f) {
            h?.forEach(add);
          }
        }
        for (final l in demo.lips ?? const <List<Offset>>[]) {
          if (l.isEmpty) continue;
          l.forEach(add);
          // Keep the head outline (see paint) inside the fit too.
          double lx = l.first.dx, rx = l.first.dx, cy = 0;
          for (final pt in l) {
            if (pt.dx < lx) lx = pt.dx;
            if (pt.dx > rx) rx = pt.dx;
            cy += pt.dy;
          }
          cy /= l.length;
          final w = rx - lx, cx = (lx + rx) / 2;
          add(Offset(cx - 1.6 * w, cy - 3.05 * w));
          add(Offset(cx + 1.6 * w, cy + 1.25 * w));
        }
        if (!x0.isFinite) return const Rect.fromLTWH(0, 0, 1, 1);
        final side = [x1 - x0, y1 - y0, 0.15].reduce((a, b) => a > b ? a : b);
        final c = Offset((x0 + x1) / 2, (y0 + y1) / 2);
        return Rect.fromCenter(
            center: c, width: side * 1.25, height: side * 1.25);
      });

  List<Offset>? _lerpPts(List<Offset>? a, List<Offset>? b, double f) {
    if (a == null) return f > 0.5 ? b : null;
    if (b == null) return f < 0.5 ? a : null;
    return [for (var i = 0; i < a.length; i++) Offset.lerp(a[i], b[i], f)!];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = demo.frames.length;
    if (n == 0) return;
    final i0 = t.floor().clamp(0, n - 1);
    final i1 = (i0 + 1).clamp(0, n - 1);
    final f = (t - i0).clamp(0.0, 1.0);

    final box = _fit();
    final scale = size.shortestSide / box.width;
    final origin = Offset(
      (size.width - box.width * scale) / 2,
      (size.height - box.height * scale) / 2,
    );
    Offset map(Offset p) => origin + (p - box.topLeft) * scale;

    // Lips: a soft outline that shows where the face is.
    final lips = demo.lips;
    if (lips != null && lips.isNotEmpty) {
      final l = _lerpPts(lips[i0.clamp(0, lips.length - 1)],
          lips[i1.clamp(0, lips.length - 1)], f);
      if (l != null && l.isNotEmpty) {
        // Faint head outline around the mouth, as a body reference.
        double minX = l.first.dx, maxX = l.first.dx, cy = 0;
        for (final pt in l) {
          if (pt.dx < minX) minX = pt.dx;
          if (pt.dx > maxX) maxX = pt.dx;
          cy += pt.dy;
        }
        cy /= l.length;
        final w = (maxX - minX) * scale;
        final c = map(Offset((minX + maxX) / 2, cy));
        canvas.drawOval(
          Rect.fromCenter(
              center: c.translate(0, -w * 0.9),
              width: w * 3.2,
              height: w * 4.3),
          Paint()
            ..color = (isDark ? Colors.white : AppColors.textDark)
                .withValues(alpha: 0.10)
            ..style = PaintingStyle.stroke
            ..strokeWidth = thin ? 1.2 : 2.5,
        );
      }
      if (l != null) {
        final p = Paint()
          ..color = (isDark ? Colors.white : AppColors.textDark)
              .withValues(alpha: 0.35);
        for (final pt in l) {
          canvas.drawCircle(map(pt), thin ? 1.0 : 2.0, p);
        }
      }
    }

    // Movement path of each wrist over the whole sign (detail view only),
    // so it is clear where the hand travels.
    final hands = demo.frames[i0].length;
    if (!thin) {
      for (var h = 0; h < hands; h++) {
        final path = Path();
        Offset? last, prev;
        var started = false;
        for (final fr in demo.frames) {
          if (h >= fr.length || fr[h] == null) continue;
          final w = map(fr[h]![0]);
          if (!started) {
            path.moveTo(w.dx, w.dy);
            started = true;
          } else {
            path.lineTo(w.dx, w.dy);
          }
          prev = last;
          last = w;
        }
        if (!started) continue;
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFFFB74D).withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
        if (last != null && prev != null && (last - prev).distance > 0.5) {
          final d = (last - prev) / (last - prev).distance;
          final n2 = Offset(-d.dy, d.dx);
          final tip = last + d * 6;
          canvas.drawPath(
            Path()
              ..moveTo(tip.dx, tip.dy)
              ..lineTo((last - d * 8 + n2 * 8).dx, (last - d * 8 + n2 * 8).dy)
              ..lineTo((last - d * 8 - n2 * 8).dx, (last - d * 8 - n2 * 8).dy)
              ..close(),
            Paint()..color = const Color(0xFFFFB74D),
          );
        }
      }
    }

    // Hands drawn as a solid, skin-coloured hand (palm + thick fingers)
    // instead of bare dots, so the hand shape is easy to read.
    const skin = [Color(0xFFF2C6A0), Color(0xFFE3B08A)];
    const edge = Color(0xFF8A5A3C);
    for (var h = 0; h < hands; h++) {
      final pts = _lerpPts(demo.frames[i0][h], demo.frames[i1][h], f);
      if (pts == null || pts.length < 21) continue;
      final m = [for (final p in pts) map(p)];
      final fill = skin[h % skin.length];
      final handSize = (m[0] - m[9]).distance;
      final fw = thin ? handSize * 0.26 : handSize * 0.24;

      final palm = Path()
        ..moveTo(m[0].dx, m[0].dy)
        ..lineTo(m[1].dx, m[1].dy)
        ..lineTo(m[5].dx, m[5].dy)
        ..lineTo(m[9].dx, m[9].dy)
        ..lineTo(m[13].dx, m[13].dy)
        ..lineTo(m[17].dx, m[17].dy)
        ..close();

      void fingers(Paint pt, double extra) {
        pt
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        for (final b in _bones) {
          final thumb = b[1] <= 4;
          pt.strokeWidth = (thumb ? fw * 1.15 : fw) + extra;
          canvas.drawLine(m[b[0]], m[b[1]], pt);
        }
      }

      // outline pass, then fill pass
      fingers(Paint()..color = edge, thin ? 1.2 : 3.0);
      canvas.drawPath(
          palm,
          Paint()
            ..color = edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = fw + (thin ? 1.2 : 3.0)
            ..strokeJoin = StrokeJoin.round);
      fingers(Paint()..color = fill, 0);
      canvas.drawPath(
          palm,
          Paint()
            ..color = fill
            ..style = PaintingStyle.fill);
      canvas.drawPath(
          palm,
          Paint()
            ..color = fill
            ..style = PaintingStyle.stroke
            ..strokeWidth = fw
            ..strokeJoin = StrokeJoin.round);

      // knuckle creases so finger bending is visible
      if (!thin) {
        final crease = Paint()
          ..color = edge.withValues(alpha: 0.45)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round;
        for (final k in const [6, 7, 10, 11, 14, 15, 18, 19, 3]) {
          canvas.drawCircle(m[k], 1.8, crease);
        }
      }
    }
  }

  @override
  bool shouldRepaint(HandSkeletonPainter old) =>
      old.t != t || old.demo != demo || old.isDark != isDark;
}
