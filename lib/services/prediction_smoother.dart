// prediction_smoother.dart
// ===========================================================
// Dart port of the Python reference `inference/smoother.py`.
//
// WHY THIS EXISTS:
// A single MediaPipe frame is noisy — adjacent frames flicker, low-confidence
// frames produce wrong letters, and hand transitions produce garbage. The
// trained model was ALWAYS meant to be used behind a majority-vote window
// (see signora_ml/inference/landmark_pipeline.py + inference_config.yaml).
// The app previously trusted one frame at a time, which is exactly why a clean
// "D" could surface as a random other letter.
//
// This smoother keeps a sliding window of recent predictions and only reports
// a letter as STABLE when enough of the recent frames agree.

import 'dart:collection';

class SmoothedPrediction {
  /// Winning label, or `noHand` / `uncertain`.
  final String label;

  /// Averaged confidence of the winning label across the window (0–1).
  final double confidence;

  /// True only when the majority-vote threshold was met this frame.
  final bool isStable;

  /// True if a hand was present in this frame (false = reset / no hand).
  final bool isHand;

  const SmoothedPrediction({
    required this.label,
    required this.confidence,
    required this.isStable,
    required this.isHand,
  });
}

class PredictionSmoother {
  static const String noHand = 'no_hand';
  static const String uncertain = 'uncertain';

  /// How many recent frames to remember.
  final int bufferSize;

  /// How many of those frames must agree before a letter is "stable".
  final int minVoteCount;

  /// Per-frame confidence floor — frames below this never enter the vote.
  /// Matches the Python `confidence_low: 0.70` in inference_config.yaml.
  final double confThreshold;

  final Queue<String> _labels = Queue<String>();
  final Queue<double> _confs = Queue<double>();

  /// Consecutive unsure frames. After [_maxUnsureRun] the old votes are
  /// dropped: the hand has moved on, so a stale letter must not lock in again.
  int _unsureRun = 0;
  static const int _maxUnsureRun = 2;

  // Defaults tuned for the app's still-photo capture cadence (~600ms/frame).
  // Python used 10/6 over 30fps video (~333ms); for slower stills we use a
  // smaller window so a steady sign locks in within ~2s instead of ~9s, while
  // still requiring genuine agreement (3 of the last 5 ≈ the same 60% rule).
  PredictionSmoother({
    this.bufferSize = 5,
    this.minVoteCount = 3,
    this.confThreshold = 0.70,
  });

  int get bufferFill => _labels.length;

  /// Feed one raw frame prediction; get back the current smoothed state.
  SmoothedPrediction update({
    required String label,
    required double confidence,
    required bool isHand,
  }) {
    // ── No hand: clear context so the next sign starts fresh ──────────────
    if (!isHand || label == noHand) {
      reset();
      return const SmoothedPrediction(
          label: noHand, confidence: 0.0, isStable: false, isHand: false);
    }

    // ── Below confidence floor (or model said "uncertain"): don't vote ────
    if (label == uncertain || confidence < confThreshold) {
      if (++_unsureRun >= _maxUnsureRun) {
        _labels.clear();
        _confs.clear();
      }
      return SmoothedPrediction(
          label: uncertain,
          confidence: confidence,
          isStable: false,
          isHand: true);
    }

    // ── Add to sliding window ─────────────────────────────────────────────
    _unsureRun = 0;
    _labels.addLast(label);
    _confs.addLast(confidence);
    if (_labels.length > bufferSize) {
      _labels.removeFirst();
      _confs.removeFirst();
    }

    // Need at least minVoteCount frames before any letter can lock in.
    if (_labels.length < minVoteCount) {
      return SmoothedPrediction(
          label: label,
          confidence: confidence,
          isStable: false,
          isHand: true);
    }

    // ── Majority vote over the window ─────────────────────────────────────
    final counts = <String, int>{};
    for (final l in _labels) {
      counts[l] = (counts[l] ?? 0) + 1;
    }
    String winner = _labels.last;
    int winnerVotes = 0;
    counts.forEach((k, v) {
      if (v > winnerVotes) {
        winnerVotes = v;
        winner = k;
      }
    });

    // The newest frame must back the winner too, so a letter that was only
    // true a moment ago is not committed after the hand has changed sign.
    final bool stable = winnerVotes >= minVoteCount && _labels.last == winner;

    // Average confidence of just the winning label's frames.
    double sum = 0.0;
    int n = 0;
    final lblIt = _labels.iterator;
    final confIt = _confs.iterator;
    while (lblIt.moveNext() && confIt.moveNext()) {
      if (lblIt.current == winner) {
        sum += confIt.current;
        n++;
      }
    }
    final double avgConf = n > 0 ? sum / n : confidence;

    return SmoothedPrediction(
      label: stable ? winner : uncertain,
      confidence: avgConf,
      isStable: stable,
      isHand: true,
    );
  }

  /// Clear the window. Call when the hand leaves, on stop/start, or on
  /// language switch.
  void reset() {
    _unsureRun = 0;
    _labels.clear();
    _confs.clear();
  }
}
