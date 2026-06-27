// flutter_integration/dart_snippets/landmark_processor.dart
// ===========================================================
// Dart implementation of the Python feature extraction pipeline.
//
// This MUST produce bit-for-bit identical output to Python's
// features/feature_extractor.py for the model to work correctly.
//
// Copy to: signora/lib/services/landmark_processor.dart
//
// Uses google_mlkit_pose_detection or mediapipe landmarks from
// your chosen Flutter MediaPipe plugin.
// The input is a List of 21 landmarks, each with x, y, z doubles.

import 'dart:math' as math;

// ── Landmark model ────────────────────────────────────────────────────────────

class HandLandmark {
  final double x;
  final double y;
  final double z;
  const HandLandmark(this.x, this.y, this.z);
}

// ── Landmark processor ────────────────────────────────────────────────────────

class LandmarkProcessor {
  static const int _numLandmarks = 21;
  static const int _wristIndex = 0;
  static const int _palmReferenceIndex = 9; // Middle MCP — same as Python

  // Joint triplets for angle computation — must match Python definition exactly
  static const List<List<int>> _jointTriplets = [
    [1, 2, 3],    // Thumb CMC → MCP → IP
    [2, 3, 4],    // Thumb MCP → IP → TIP
    [5, 6, 7],    // Index MCP → PIP → DIP
    [6, 7, 8],
    [9, 10, 11],  // Middle
    [10, 11, 12],
    [13, 14, 15], // Ring
    [14, 15, 16],
    [17, 18, 19], // Pinky
    [18, 19, 20],
    [0, 5, 9],    // Palm arch
    [0, 9, 13],
    [0, 13, 17],
    [5, 9, 13],
    [9, 13, 17],
  ];

  // Distance pairs — must match Python definition exactly
  static const List<List<int>> _distancePairs = [
    [4, 8], [4, 12], [4, 16], [4, 20],   // Thumb to fingertips
    [8, 0], [12, 0], [16, 0], [20, 0],   // Fingertips to wrist
    [8, 12], [12, 16], [16, 20],          // Adjacent fingertip spread
    [5, 9], [9, 13], [13, 17],            // MCP row
    [5, 8], [9, 12], [13, 16], [17, 20], // Finger extension
  ];

  /// Process 21 hand landmarks into a 99-element feature vector.
  ///
  /// Input:  List of 21 [HandLandmark] from MediaPipe.
  /// Output: List<double> of length 99 ready for TFLite inference.
  ///
  /// Returns null if landmarks are degenerate (all same position).
  static List<double>? process(List<HandLandmark> landmarks) {
    if (landmarks.length != _numLandmarks) {
      return null;
    }

    // ── Step 1: Normalise (translate to wrist, scale by palm size) ────────
    final norm = _normalise(landmarks);
    if (norm == null) return null;

    // ── Step 2: Flatten coordinates (63 features) ─────────────────────────
    final coords = <double>[];
    for (final lm in norm) {
      coords.add(lm.x);
      coords.add(lm.y);
      coords.add(lm.z);
    }

    // ── Step 3: Inter-joint angles (15 features) ──────────────────────────
    final angles = <double>[];
    for (final triplet in _jointTriplets) {
      angles.add(_jointAngle(norm, triplet[0], triplet[1], triplet[2]));
    }

    // ── Step 4: Key distances (18 features) ───────────────────────────────
    final dists = <double>[];
    for (final pair in _distancePairs) {
      dists.add(_distance(norm[pair[0]], norm[pair[1]]));
    }

    // ── Step 5: Palm orientation (3 features) ─────────────────────────────
    final orientation = _palmOrientation(norm);

    // ── Step 6: Concatenate → (99,) ───────────────────────────────────────
    final features = [...coords, ...angles, ...dists, ...orientation];

    assert(features.length == 99,
        'Feature length mismatch: ${features.length} (expected 99)');

    return features;
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  static List<HandLandmark>? _normalise(List<HandLandmark> raw) {
    final wrist = raw[_wristIndex];

    // Translate: subtract wrist
    final translated = raw.map((lm) => HandLandmark(
          lm.x - wrist.x,
          lm.y - wrist.y,
          lm.z - wrist.z,
        )).toList();

    // Scale: divide by palm size (wrist → middle MCP distance)
    final palimRef = translated[_palmReferenceIndex];
    final palmSize = math.sqrt(
      palimRef.x * palimRef.x +
      palimRef.y * palimRef.y +
      palimRef.z * palimRef.z,
    );

    if (palmSize < 1e-6) return null; // degenerate

    return translated.map((lm) => HandLandmark(
          lm.x / palmSize,
          lm.y / palmSize,
          lm.z / palmSize,
        )).toList();
  }

  static double _jointAngle(
    List<HandLandmark> lm,
    int a,
    int b,
    int c,
  ) {
    // Vectors from B→A and B→C
    final bax = lm[a].x - lm[b].x;
    final bay = lm[a].y - lm[b].y;
    final baz = lm[a].z - lm[b].z;
    final bcx = lm[c].x - lm[b].x;
    final bcy = lm[c].y - lm[b].y;
    final bcz = lm[c].z - lm[b].z;

    final dot = bax * bcx + bay * bcy + baz * bcz;
    final normBA = math.sqrt(bax * bax + bay * bay + baz * baz);
    final normBC = math.sqrt(bcx * bcx + bcy * bcy + bcz * bcz);

    if (normBA < 1e-8 || normBC < 1e-8) return 0.0;

    final cosAngle = (dot / (normBA * normBC)).clamp(-1.0, 1.0);
    return math.acos(cosAngle);
  }

  static double _distance(HandLandmark a, HandLandmark b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    final dz = a.z - b.z;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  static List<double> _palmOrientation(List<HandLandmark> lm) {
    // Palm plane: wrist → index MCP  ×  wrist → pinky MCP
    final ix = lm[5].x - lm[0].x;
    final iy = lm[5].y - lm[0].y;
    final iz = lm[5].z - lm[0].z;
    final px = lm[17].x - lm[0].x;
    final py = lm[17].y - lm[0].y;
    final pz = lm[17].z - lm[0].z;

    // Cross product → palm normal
    var nx = iy * pz - iz * py;
    var ny = iz * px - ix * pz;
    var nz = ix * py - iy * px;

    final norm = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (norm < 1e-8) return [0.0, 0.0, 0.0];
    nx /= norm;
    ny /= norm;
    nz /= norm;

    final roll  = math.atan2(ny, nz);
    final pitch = math.atan2(nx, nz);
    final yaw   = math.atan2(nx, ny);

    return [roll, pitch, yaw];
  }
}
