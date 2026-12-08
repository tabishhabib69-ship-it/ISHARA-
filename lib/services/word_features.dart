import 'dart:math' as math;

/// Dart twin of ml/words_features.py — must stay identical.
///
/// A clip is a list of frames; each frame has two hand slots of 21 (x, y)
/// points in normalised image coordinates, or null when that hand is missing.
class WordFeatures {
  static const int seqLen = 24;
  static const int perHand = 42 + 42 + 1;

  static int featDim(int nHands) => perHand * nHands;

  /// [clip]: frames x 2 slots, each slot null or 21 points [x, y].
  /// [nHands]: 2 for the PSL word model, 1 for the ASL word model (main hand only).
  /// Returns [seqLen * featDim(nHands)] values, frame-major.
  static List<double> extract(List<List<List<List<double>>?>> clip, int nHands) {
    var seq = _canonicalise(clip);
    if (nHands == 1) {
      // The ASL data keeps only frames where the main hand is visible.
      seq = seq.where((f) => f[0] != null).toList();
    }
    seq = _trim(seq, nHands);
    final dim = featDim(nHands);
    final out = List<double>.filled(seqLen * dim, 0.0);
    if (seq.isEmpty) return out;
    final idx = resampleIdx(seq.length, seqLen);
    for (var t = 0; t < seqLen; t++) {
      _frameFeatures(seq[idx[t]], nHands, out, t * dim);
    }
    return out;
  }

  /// The hand seen in more frames goes to slot 0.
  static List<List<List<List<double>>?>> _canonicalise(List<List<List<List<double>>?>> clip) {
    var c0 = 0, c1 = 0;
    for (final f in clip) {
      if (f[0] != null) c0++;
      if (f[1] != null) c1++;
    }
    if (c1 > c0) return clip.map((f) => [f[1], f[0]]).toList();
    return clip;
  }

  static List<List<List<List<double>>?>> _trim(List<List<List<List<double>>?>> seq, int nHands) {
    bool any(List<List<List<double>>?> f) {
      for (var h = 0; h < nHands; h++) {
        if (f[h] != null) return true;
      }
      return false;
    }
    var a = 0, b = seq.length - 1;
    while (a <= b && !any(seq[a])) {
      a++;
    }
    while (b >= a && !any(seq[b])) {
      b--;
    }
    if (a > b) return seq;
    return seq.sublist(a, b + 1);
  }

  /// numpy: np.round(np.linspace(0, n - 1, t)) — round half to even.
  static List<int> resampleIdx(int n, int t) {
    final step = t > 1 ? (n - 1) / (t - 1) : 0.0;
    return List<int>.generate(t, (i) {
      final v = i == t - 1 ? (n - 1).toDouble() : i * step;
      final fl = v.floorToDouble();
      final frac = v - fl;
      int r;
      if (frac > 0.5) {
        r = fl.toInt() + 1;
      } else if (frac < 0.5) {
        r = fl.toInt();
      } else {
        r = fl.toInt().isEven ? fl.toInt() : fl.toInt() + 1;
      }
      return r.clamp(0, n - 1);
    });
  }

  static void _frameFeatures(List<List<List<double>>?> f, int nHands, List<double> out, int base) {
    for (var h = 0; h < nHands; h++) {
      final hand = f[h];
      if (hand == null) continue;
      final o = base + h * perHand;
      for (var i = 0; i < 21; i++) {
        out[o + 2 * i] = hand[i][0] - 0.5;
        out[o + 2 * i + 1] = hand[i][1] - 0.5;
      }
      final wx = hand[0][0], wy = hand[0][1];
      final dx9 = hand[9][0] - wx, dy9 = hand[9][1] - wy;
      final size = math.sqrt(dx9 * dx9 + dy9 * dy9);
      final s = size > 1e-4 ? size : 1.0;
      for (var i = 0; i < 21; i++) {
        out[o + 42 + 2 * i] = (hand[i][0] - wx) / s;
        out[o + 42 + 2 * i + 1] = (hand[i][1] - wy) / s;
      }
      out[o + 84] = 1.0;
    }
  }
}
