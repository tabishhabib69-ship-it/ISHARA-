import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:video_player/video_player.dart';

import '../l10n/app_lang.dart';
import '../learning/sign_aids.dart';
import '../learning/sign_video_cache.dart';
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

  /// PSL words are shown in Urdu (even when the app is in English), ASL
  /// words follow the app language.
  bool get showUrdu => isUrdu || key == 'pslw';

  /// Name shown on the card / dialog.
  String get localTitle => WordLabels.localized(word, urdu: showUrdu);

  /// The same word in the other language, shown smaller underneath.
  String? get localSubtitle => WordLabels.alternate(word, urdu: showUrdu);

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

/// Plays [c] muted in a loop over its middle part only. The PSL clips fade in
/// from black and out to black, so looping the whole file flashes black.
/// [onFirstFrame] runs once the first real frame is on screen.
Future<void> playTrimmedLoop(
    VideoPlayerController c, VoidCallback onFirstFrame) async {
  final total = c.value.duration;
  final trim =
      Duration(milliseconds: (total.inMilliseconds ~/ 6).clamp(0, 600).toInt());
  final end = total - trim;
  var shown = false;
  void tick() {
    final v = c.value;
    if (!v.isInitialized) return;
    if (!shown && v.position >= trim + const Duration(milliseconds: 60)) {
      shown = true;
      onFirstFrame();
    }
    if (v.isPlaying && end > trim && v.position >= end) {
      c.seekTo(trim);
    }
  }

  c.addListener(tick);
  await c.setLooping(false);
  await c.setVolume(0);
  await c.seekTo(trim);
  await c.play();
}

/// Real sign videos (word -> https URL), assets/word_signs/psl_videos.json.
/// A word listed here is played as a video in its dialog; the hand drawing is
/// the fallback if the video cannot load (offline, bad link).
class SignVideos {
  static final Map<String, Map<String, String>> _maps = {};

  static Future<String?> urlFor(String key, String word) async {
    final file = key == 'pslw'
        ? 'psl_videos'
        : key == 'aslw'
            ? 'asl_videos'
            : null;
    if (file == null) return null;
    try {
      _maps[file] ??= (jsonDecode(await rootBundle
              .loadString('assets/word_signs/$file.json')) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, v as String));
    } catch (_) {
      return null;
    }
    return _maps[file]![word];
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
                    (WordLabels.urduAny(d.word) ?? '').contains(q) ||
                    d.title.contains(q))
                .toList();
        return CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(
                  (widget.isPsl || isUrdu)
                      ? 'اشارہ دیکھنے کے لیے لفظ پر ٹیپ کریں · ${all.length} ${widget.isPsl ? 'PSL' : 'ASL'} الفاظ'
                      : '${all.length} ASL words · tap a word to see its sign',
                  textDirection: (widget.isPsl || isUrdu)
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  textAlign: (widget.isPsl || isUrdu)
                      ? TextAlign.right
                      : TextAlign.left,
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
                    hintText: (widget.isPsl || isUrdu)
                        ? 'لفظ تلاش کریں'
                        : 'Search a word',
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
                  (context, i) {
                    return _VideoPrefetch(
                      demo: items[i],
                      child: RepaintBoundary(
                        child: _WordCard(
                          demo: items[i],
                          isDark: isDark,
                          onTap: () =>
                              showWordSignDialog(context, items[i], isDark),
                        ),
                      ),
                    );
                  },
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

/// Downloads a word's sign video into [SignVideoCache] shortly after its card
/// appears, so tapping the card opens an already-cached (instant) video.
/// The short delay skips cards that only flash past during a fast scroll.
class _VideoPrefetch extends StatefulWidget {
  final WordDemo demo;
  final Widget child;
  const _VideoPrefetch({required this.demo, required this.child});

  @override
  State<_VideoPrefetch> createState() => _VideoPrefetchState();
}

class _VideoPrefetchState extends State<_VideoPrefetch> {
  Timer? _t;
  String? _url;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 250), () async {
      final url =
          await SignVideos.urlFor(widget.demo.key, widget.demo.word);
      if (url != null && mounted) {
        _url = url;
        SignVideoCache.instance.prefetch(url);
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    if (_url != null) SignVideoCache.instance.cancelPrefetch(_url!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The frame of [d] that shows the most hand points (the middle frame often
/// has no hand detected), cached per word.
final Map<WordDemo, double> _bestFrameCache = {};
double bestStillFrame(WordDemo d) => _bestFrameCache.putIfAbsent(d, () {
      var best = 0, bestScore = -1.0;
      final mid = (d.frames.length - 1) / 2;
      for (var i = 0; i < d.frames.length; i++) {
        var hands = 0;
        for (final h in d.frames[i]) {
          if (h != null) hands++;
        }
        // more hands first; among equals prefer frames near the middle
        final score = hands * 1000 - (i - mid).abs();
        if (score > bestScore) {
          bestScore = score;
          best = i;
        }
      }
      return best.toDouble();
    });

class _WordCard extends StatelessWidget {
  final WordDemo demo;
  final bool isDark;
  final VoidCallback onTap;
  const _WordCard(
      {required this.demo,
      required this.isDark,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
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
                child: Stack(
                  children: [
                    Positioned.fill(
                      // Still frame (middle of the sign): painted once and
                      // cached, like the alphabet cards. The animation plays
                      // when the card is opened.
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: HandSkeletonPainter(
                          demo: demo,
                          t: bestStillFrame(demo),
                          isDark: isDark,
                          thin: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                demo.localTitle,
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
  VideoPlayerController? _video;
  bool _videoReady = false;
  bool _loadingVideo = false;

  @override
  void initState() {
    super.initState();
    WordMedia.find(widget.demo.key, widget.demo.word).then((p) {
      if (mounted && p != null) setState(() => _media = p);
    });
    _ctrl = AnimationController(vsync: this, duration: _duration)..repeat();
    _loadVideo();
  }

  Future<void> _loadVideo() async {
    final url = await SignVideos.urlFor(widget.demo.key, widget.demo.word);
    if (url == null || !mounted) return;
    setState(() => _loadingVideo = true);
    var file = await SignVideoCache.instance.fileFor(url);
    if (file == null && mounted) {
      file = await SignVideoCache.instance.fileFor(url); // one retry
    }
    if (file == null || !mounted) {
      if (mounted) setState(() => _loadingVideo = false);
      return;
    }
    final c = VideoPlayerController.file(file);
    _video = c;
    try {
      await c.initialize();
      if (!mounted) return;
      await playTrimmedLoop(c, () {
        if (mounted) {
          setState(() {
            _videoReady = true;
            _loadingVideo = false;
          });
        }
      });
    } catch (_) {
      // Offline or the link is gone: keep showing the hand drawing.
      if (mounted) {
        setState(() {
          _videoReady = false;
          _loadingVideo = false;
        });
      }
    }
  }

  Duration get _duration => Duration(milliseconds: _slow ? 3600 : 1800);

  @override
  void dispose() {
    _ctrl.dispose();
    _video?.dispose();
    _tts.stop();
    super.dispose();
  }

  /// Urdu voice for PSL words (falls back to English if not installed).
  Future<void> _speak() async {
    final urduWord = WordLabels.urduAny(widget.demo.word);
    if (widget.demo.showUrdu && urduWord != null) {
      final ok = await _tts.isLanguageAvailable('ur-PK');
      if (ok == true) {
        await _tts.setLanguage('ur-PK');
        await _tts.speak(urduWord);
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
    if (_videoReady) _video?.setPlaybackSpeed(_slow ? 0.5 : 1.0);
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
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.demo.localTitle,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w800,
                      fontSize: 24,
                      color: isDark ? Colors.white : AppColors.textDark,
                    ),
                  ),
                  if (widget.demo.localSubtitle != null)
                    Text(
                      widget.demo.localSubtitle!,
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: AppColors.primary,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    widget.demo.showUrdu
                        ? 'کیمرے کے سامنے یہی حرکت دہرائیں'
                        : 'Copy the movement in front of the camera',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 12,
                      color: isDark ? Colors.white60 : AppColors.textLight,
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    child: _loadingVideo && !_videoReady
                        ? Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2)),
                                const SizedBox(width: 8),
                                Text(
                                  widget.demo.showUrdu
                                      ? 'ویڈیو لوڈ ہو رہی ہے…'
                                      : 'Loading video…',
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white60
                                        : AppColors.textLight,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox(width: double.infinity),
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
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: _videoReady && _video != null
                            ? ClipRRect(
                                key: const ValueKey('video'),
                                borderRadius: BorderRadius.circular(20),
                                child: FittedBox(
                                  fit: BoxFit.contain,
                                  clipBehavior: Clip.hardEdge,
                                  child: SizedBox(
                                    width: _video!.value.size.width,
                                    height: _video!.value.size.height,
                                    child: VideoPlayer(_video!),
                                  ),
                                ),
                              )
                            : _media != null
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(20),
                                    child: Image.asset(_media!,
                                        fit: BoxFit.contain),
                                  )
                                : AnimatedBuilder(
                                    key: const ValueKey('hand'),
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
                  ),
                  if (_videoReady && widget.demo.key == 'aslw')
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Video: ASL Signbank (2026), aslsignbank.com, CC BY-NC-SA 4.0',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 10,
                          color: isDark ? Colors.white54 : AppColors.textLight,
                        ),
                      ),
                    ),
                  MeaningAidRow(
                      word: widget.demo.word,
                      isDark: isDark,
                      urdu: widget.demo.showUrdu),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _toggleSpeed,
                          icon: Icon(_slow
                              ? Icons.speed_rounded
                              : Icons.slow_motion_video_rounded),
                          label: Text(_slow
                              ? (widget.demo.showUrdu ? 'عام رفتار' : 'Normal')
                              : (widget.demo.showUrdu ? 'آہستہ' : 'Slow')),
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
                          label: Text(widget.demo.showUrdu ? 'سنیں' : 'Speak'),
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
    canvas.clipRect(Offset.zero & size);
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

    // Realistic hand: forearm + sleeve, shaded palm, tapered fingers with
    // highlights, nails and knuckle creases.
    for (var h = 0; h < hands; h++) {
      final pts = _lerpPts(demo.frames[i0][h], demo.frames[i1][h], f);
      if (pts == null || pts.length < 21) continue;
      final m = [for (final p in pts) map(p)];
      _drawHand(canvas, m, h);
    }
  }

  static const _chains = [
    [1, 2, 3, 4], // thumb
    [5, 6, 7, 8], // index
    [9, 10, 11, 12], // middle
    [13, 14, 15, 16], // ring
    [17, 18, 19, 20], // pinky
  ];
  // Finger thickness relative to the middle finger.
  static const _fingerScale = [1.12, 0.96, 1.0, 0.94, 0.82];
  // Taper from knuckle to tip.
  static const _taper = [1.0, 0.93, 0.86, 0.78];

  static void _cap(
      Canvas c, Offset a, Offset b, double ra, double rb, Paint p) {
    c.drawCircle(a, ra, p);
    c.drawCircle(b, rb, p);
    final d = b - a;
    final len = d.distance;
    if (len < 0.01) return;
    final nr = Offset(-d.dy, d.dx) / len;
    c.drawPath(
        Path()
          ..moveTo((a + nr * ra).dx, (a + nr * ra).dy)
          ..lineTo((b + nr * rb).dx, (b + nr * rb).dy)
          ..lineTo((b - nr * rb).dx, (b - nr * rb).dy)
          ..lineTo((a - nr * ra).dx, (a - nr * ra).dy)
          ..close(),
        p);
  }

  void _drawHand(Canvas canvas, List<Offset> m, int hand) {
    final hs = (m[0] - m[9]).distance;
    if (hs < 4) return;
    final r = hs * 0.115; // middle-finger base radius
    final line = thin ? 1.0 : 1.6; // outline thickness
    final big = hs > 28;

    const skinLight = Color(0xFFF7D2B0);
    const skinDark = Color(0xFFDDA27C);
    const edge = Color(0xFF7A4B31);
    const sleeve = Color(0xFF3B4580);
    const sleeveEdge = Color(0xFF262D5C);

    var minX = m[0].dx, maxX = m[0].dx, minY = m[0].dy, maxY = m[0].dy;
    for (final p in m) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    final bounds = Rect.fromLTRB(minX - r, minY - r, maxX + r, maxY + r);
    final shade = Paint()
      ..isAntiAlias = true
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: hand == 0
            ? const [skinLight, skinDark]
            : const [Color(0xFFF3C9A5), Color(0xFFD59673)],
      ).createShader(bounds);
    final outline = Paint()
      ..isAntiAlias = true
      ..color = edge;

    // ── forearm + sleeve (points away from the fingers) ──────────────────
    final dir = (m[0] - m[9]) / hs;
    final wrist = m[0];
    final armEnd = wrist + dir * hs * 0.55;
    final sleeveEnd = wrist + dir * hs * 2.2;
    _cap(canvas, wrist, armEnd, r * 1.35 + line, r * 1.5 + line, outline);
    _cap(canvas, wrist + dir * hs * 0.42, sleeveEnd, r * 1.85 + line,
        r * 2.0 + line, Paint()..color = sleeveEdge);
    _cap(canvas, wrist, armEnd, r * 1.35, r * 1.5, shade);
    _cap(canvas, wrist + dir * hs * 0.42, sleeveEnd, r * 1.85, r * 2.0,
        Paint()..color = sleeve);

    // ── palm ──────────────────────────────────────────────────────────────
    final palm = Path()
      ..moveTo(m[0].dx, m[0].dy)
      ..lineTo(m[1].dx, m[1].dy)
      ..lineTo(m[5].dx, m[5].dy)
      ..lineTo(m[9].dx, m[9].dy)
      ..lineTo(m[13].dx, m[13].dy)
      ..lineTo(m[17].dx, m[17].dy)
      ..close();
    canvas.drawPath(
        palm,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 1.9 + line * 2
          ..strokeJoin = StrokeJoin.round);
    canvas.drawPath(palm, shade..style = PaintingStyle.fill);
    canvas.drawPath(
        palm,
        Paint()
          ..shader = shade.shader
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 1.9
          ..strokeJoin = StrokeJoin.round);

    // ── fingers: outline pass, then skin pass ────────────────────────────
    // Thumb is drawn last so it sits in front of the palm.
    const order = [4, 3, 2, 1, 0];
    for (final pass in [0, 1]) {
      for (final fi in order) {
        final ch = _chains[fi];
        final base = r * _fingerScale[fi];
        for (var k = 0; k < 3; k++) {
          final ra = base * _taper[k] + (pass == 0 ? line : 0);
          final rb = base * _taper[k + 1] + (pass == 0 ? line : 0);
          _cap(canvas, m[ch[k]], m[ch[k + 1]], ra, rb,
              pass == 0 ? outline : (Paint()..shader = shade.shader));
        }
      }
    }

    if (!big) return;

    // ── highlights (one translucent stroke per finger, no double alpha) ──
    final hl = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = r * 0.42;
    final off = Offset(-r * 0.28, -r * 0.28);
    for (var fi = 0; fi < 5; fi++) {
      final ch = _chains[fi];
      final path = Path()..moveTo(m[ch[0]].dx + off.dx, m[ch[0]].dy + off.dy);
      for (var k = 1; k < 4; k++) {
        path.lineTo(m[ch[k]].dx + off.dx, m[ch[k]].dy + off.dy);
      }
      canvas.drawPath(path, hl);
    }

    // ── nails ─────────────────────────────────────────────────────────────
    for (var fi = 0; fi < 5; fi++) {
      final ch = _chains[fi];
      final tip = m[ch[3]], prev = m[ch[2]];
      final d = tip - prev;
      final len = d.distance;
      if (len < 0.01) continue;
      final u = d / len;
      final rr = r * _fingerScale[fi] * _taper[3];
      final c = tip - u * rr * 0.25;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(u.direction + 1.5708);
      final nail = Rect.fromCenter(
          center: Offset.zero, width: rr * 1.15, height: rr * 1.35);
      canvas.drawRRect(
          RRect.fromRectAndRadius(nail, Radius.circular(rr * 0.5)),
          Paint()..color = const Color(0xFFFBE3D3));
      canvas.drawRRect(
          RRect.fromRectAndRadius(nail, Radius.circular(rr * 0.5)),
          Paint()
            ..color = edge.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.9);
      canvas.restore();
    }

    // ── knuckle creases ───────────────────────────────────────────────────
    final crease = Paint()
      ..color = edge.withValues(alpha: 0.38)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var fi = 1; fi < 5; fi++) {
      final ch = _chains[fi];
      for (final k in const [1, 2]) {
        final a = m[ch[k - 1]], b = m[ch[k + 1]];
        final d = b - a;
        final len = d.distance;
        if (len < 0.01) continue;
        final nr = Offset(-d.dy, d.dx) / len;
        final w = r * _fingerScale[fi] * _taper[k] * 0.55;
        canvas.drawLine(m[ch[k]] - nr * w, m[ch[k]] + nr * w, crease);
      }
    }
  }

  @override
  bool shouldRepaint(HandSkeletonPainter old) =>
      old.t != t || old.demo != demo || old.isDark != isDark;
}
