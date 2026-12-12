import 'tflite_service.dart';
import 'word_features.dart';
import 'word_labels.dart';

typedef WordClip = List<List<List<List<double>>?>>;

/// Word mode (dynamic signs): turns a stream of per-frame hand landmarks into
/// recognised words.
///
/// Frames are collected while hands are visible. While signing, the latest
/// ~2 s are classified every few frames and a word is committed as soon as two
/// checks in a row agree with high confidence. If that never happens, the
/// whole clip is classified once the hands drop.
///
/// The recogniser holds no UI state: it reports through callbacks.
class WordRecognizer {
  WordRecognizer({
    required this.inference,
    required this.language,
    required this.onStatus,
    required this.onCommit,
    required this.onUncertain,
  });

  final SignoraInferenceService inference;

  /// Currently selected word language (drives hands count + frame shape).
  SignLanguage language;

  /// Short status text for the camera overlay.
  final void Function(String status) onStatus;

  /// A word was recognised. [alternatives] are other likely words.
  final void Function(WordGuess word, List<WordGuess> alternatives) onCommit;

  /// Clip classified but confidence too low — let the user pick.
  final void Function(List<WordGuess> top) onUncertain;

  final WordClip _clip = [];
  DateTime _lastHandTime = DateTime.now();
  DateTime _cooldownUntil = DateTime.fromMillisecondsSinceEpoch(0);
  int _framesSinceTry = 0;
  bool _busy = false;
  bool _disposed = false;
  String _peekLabel = '';
  int _peekStreak = 0;
  bool _awaitRelease = false; // word added mid-sign: wait for hands to drop

  static const _endGapMs = 350;        // hands gone this long → sign finished
  static const _maxFrames = 30;        // ~4 s: classify even if hands stay up
  static const _peekEvery = 4;         // frames between "maybe…" previews
  // Stricter than before so a hand just moving around isn't read as a word.
  // Anything below these is shown as "which word was it?" for the user to pick.
  static const _stableConf = 0.70;     // same word 3x in a row, this sure
  static const _stablePeeks = 3;
  static const _minConfidence = 0.60;
  static const _minMargin = 0.20;      // best guess must beat the 2nd by this
  static const _minHandFrames = 8;     // a real sign has at least this many

  /// Clears the in-progress clip and release lock (not the cooldown).
  void reset() {
    _resetClip();
    _awaitRelease = false;
  }

  void dispose() => _disposed = true;

  void _resetClip() {
    _clip.clear();
    _framesSinceTry = 0;
    _peekLabel = '';
    _peekStreak = 0;
  }

  /// One processed camera frame ([json] null = no hand).
  void frame(Map<String, dynamic>? json) {
    final now = DateTime.now();
    final slots = <List<List<double>>?>[null, null];
    final w = (json?['w'] as num?)?.toDouble() ?? 0;
    final h = (json?['h'] as num?)?.toDouble() ?? 0;
    for (final hand in (json?['hands'] as List<dynamic>? ?? const [])) {
      final m = hand as Map<String, dynamic>;
      final pts = (m['points'] as List<dynamic>)
          .map((p) => _toDatasetFrame(
              (p as List<dynamic>).map((v) => (v as num).toDouble()).toList(),
              w,
              h))
          .toList();
      final slot = m['side'] == 'Left' ? 0 : 1;
      if (slots[slot] == null) {
        slots[slot] = pts;
      } else {
        slots[1 - slot] ??= pts;
      }
    }
    final hasHand = slots[0] != null || slots[1] != null;
    if (now.isBefore(_cooldownUntil)) return; // just added a word
    if (_awaitRelease) {
      if (hasHand) return; // same sign still held — don't add it twice
      _awaitRelease = false;
      onStatus('Show the next word sign');
    }
    if (hasHand) {
      _clip.add(slots);
      _lastHandTime = now;
      _framesSinceTry++;
      if (_clip.length >= 8 && _framesSinceTry >= _peekEvery && !_busy) {
        _framesSinceTry = 0;
        _peek(List.of(_clip));
      }
    } else if (_clip.isNotEmpty) {
      _clip.add(slots);
    }
    final ended = _clip.isNotEmpty &&
        (now.difference(_lastHandTime).inMilliseconds > _endGapMs ||
            _clip.length >= _maxFrames);
    if (ended) {
      final clip = List.of(_clip);
      _resetClip();
      _classifyFinal(clip);
    } else if (_clip.isEmpty) {
      onStatus('Show a word sign, then lower your hands');
    }
  }

  /// The word datasets were filmed in a different shape of frame than the
  /// phone's portrait preview (PSL: 16:9 landscape webcams, ASL: 3:4 portrait
  /// phones). MediaPipe's x/y are fractions of width/height, so the same hand
  /// looks squashed or stretched unless the points are placed into a virtual
  /// frame of the dataset's shape (same height or width, centred).
  List<double> _toDatasetFrame(List<double> p, double w, double h) {
    if (w <= 0 || h <= 0) return p;
    final target = language == SignLanguage.pslWords ? 16 / 9 : 3 / 4;
    final phone = w / h;
    if (target > phone) {
      final vw = h * target; // wider virtual frame, same height
      return [(p[0] * w + (vw - w) / 2) / vw, p[1]];
    } else {
      final vh = w / target; // taller virtual frame, same width
      return [p[0], (p[1] * h + (vh - h) / 2) / vh];
    }
  }

  /// Best guesses for [clip], best first. The clip and its mirror image are
  /// both classified and averaged (left- and right-handed signing).
  Future<List<WordGuess>> _predict(WordClip clip) async {
    final lang = language;
    final key = lang.code;
    WordClip mirror(WordClip c) => [
          for (final f in c)
            [
              for (final hand in f)
                hand == null ? null : [for (final pt in hand) [1 - pt[0], pt[1]]]
            ]
        ];
    final runs = await Future.wait([
      inference.predictWordAsync(
          WordFeatures.extract(clip, lang.wordHands), WordFeatures.seqLen),
      inference.predictWordAsync(
          WordFeatures.extract(mirror(clip), lang.wordHands), WordFeatures.seqLen),
    ]);
    if (_disposed || lang != language) return const [];
    final score = <String, double>{};
    for (final run in runs) {
      for (final g in run) {
        score[g.label] = (score[g.label] ?? 0) + g.confidence / runs.length;
      }
    }
    return [
      for (final e in score.entries)
        if (WordLabels.isShown(key, e.key)) WordGuess(e.key, e.value)
    ]..sort((a, b) => b.confidence.compareTo(a.confidence));
  }

  /// How far the best guess is ahead of the runner-up (1.0 if there is none).
  double _margin(List<WordGuess> top) =>
      top.length < 2 ? 1.0 : top[0].confidence - top[1].confidence;

  List<WordGuess> _alternatives(List<WordGuess> top) =>
      top.skip(1).take(3).where((a) => a.confidence >= 0.05).toList();

  /// While signing: show what the model thinks so far, and commit early once
  /// the same word is seen confidently twice in a row.
  Future<void> _peek(WordClip clip) async {
    _busy = true;
    try {
      final top = await _predict(clip);
      if (top.isEmpty || _clip.isEmpty || _disposed) return;
      final g = top.first;
      final sure = g.confidence >= _stableConf && _margin(top) >= _minMargin;
      if (g.label == _peekLabel && sure) {
        _peekStreak++;
      } else {
        _peekLabel = g.label;
        _peekStreak = sure ? 1 : 0;
      }
      if (_peekStreak >= _stablePeeks) {
        _awaitRelease = true;
        _commit(g, _alternatives(top));
        return;
      }
      onStatus(
          'Reading sign… maybe "${WordLabels.display(language.code, g.label)}"');
    } finally {
      _busy = false;
    }
  }

  /// Hands dropped (sign finished): classify the whole movement once.
  Future<void> _classifyFinal(WordClip clip) async {
    final handFrames = clip.where((f) => f[0] != null || f[1] != null).length;
    if (handFrames < _minHandFrames) return;
    final top = await _predict(clip);
    if (top.isEmpty || _disposed) return;
    final g = top.first;
    if (g.confidence >= _minConfidence && _margin(top) >= _minMargin) {
      _commit(g, _alternatives(top));
    } else {
      onUncertain(top.take(3).toList());
    }
  }

  void _commit(WordGuess g, List<WordGuess> alternatives) {
    _resetClip();
    _cooldownUntil = DateTime.now().add(const Duration(milliseconds: 600));
    onCommit(g, alternatives);
  }
}
