import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What is wrong with the camera conditions, most important first.
enum GuidanceIssue { dark, outside, fingers, far, noHand }

extension GuidanceIssueX on GuidanceIssue {
  String get message => switch (this) {
        GuidanceIssue.dark => 'Improve lighting.',
        GuidanceIssue.outside => 'Keep your hand inside the frame.',
        GuidanceIssue.fingers => 'Keep your fingers visible.',
        GuidanceIssue.far => 'Move your hand closer.',
        GuidanceIssue.noHand => 'Show your hand to the camera.',
      };
}

class GuidanceState {
  /// null = conditions are suitable (when [ready]).
  final GuidanceIssue? issue;
  /// False until enough frames have been judged.
  final bool ready;
  const GuidanceState(this.issue, {this.ready = true});
  static const idle = GuidanceState(null, ready: false);
  bool get good => ready && issue == null;
}

/// Turns the per-frame checks done natively (brightness from the Y plane,
/// hand position / completeness / size from MediaPipe's 21 landmarks) into a
/// steady message. A change needs a few consecutive frames so the banner
/// does not flicker while the hand moves.
class CameraGuidanceController {
  CameraGuidanceController({
    MethodChannel? channel,
    this.warnFrames = 4,
    this.goodFrames = 3,
    this.noHandFrames = 6,
  }) : _channel = channel ?? const MethodChannel('com.example.signora/hand_landmark');

  final MethodChannel _channel;
  final int warnFrames, goodFrames, noHandFrames;
  final ValueNotifier<GuidanceState> state = ValueNotifier(GuidanceState.idle);

  GuidanceIssue? _candidate;
  bool _candidateIsGood = false;
  int _streak = 0;
  bool _queryBusy = false;
  int _lastQueryMs = 0;

  /// Feed the raw result of `detectLandmarksYuv` (null = no hand).
  void onResult(String? result) {
    if (result == null) {
      _maybeCheckDarkness();
      _judge(_darkSeen ? GuidanceIssue.dark : GuidanceIssue.noHand);
      return;
    }
    try {
      final g = (jsonDecode(result) as Map<String, dynamic>)['guidance']
          as Map<String, dynamic>?;
      _darkSeen = false;
      _judge(pickIssue(((g?['issues']) as List?)?.cast<String>() ?? const []));
    } catch (_) {
      // Malformed frame: ignore, keep the current message.
    }
  }

  bool _darkSeen = false;

  /// No hand means no JSON, so ask native for the brightness it measured
  /// (tiny call, no image data, at most twice a second).
  void _maybeCheckDarkness() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_queryBusy || now - _lastQueryMs < 500) return;
    _queryBusy = true;
    _lastQueryMs = now;
    _channel.invokeMethod<String>('frameQuality').then((r) {
      if (r == null) return;
      final b = (jsonDecode(r) as Map<String, dynamic>)['brightness'] as num?;
      _darkSeen = b != null && b >= 0 && b < lowLightLuma;
    }).catchError((_) {}).whenComplete(() => _queryBusy = false);
  }

  /// Must match LOW_LIGHT_LUMA in MainActivity.kt.
  static const lowLightLuma = 60;

  /// Highest-priority issue from the native issue list.
  static GuidanceIssue? pickIssue(List<String> issues) {
    for (final i in const ['dark', 'outside', 'fingers', 'far']) {
      if (issues.contains(i)) {
        return GuidanceIssue.values.firstWhere((e) => e.name == i);
      }
    }
    return null;
  }

  void _judge(GuidanceIssue? issue) {
    final good = issue == null;
    if (good == _candidateIsGood && issue == _candidate && _streak > 0) {
      _streak++;
    } else {
      _candidate = issue;
      _candidateIsGood = good;
      _streak = 1;
    }
    final need = good
        ? goodFrames
        : (issue == GuidanceIssue.noHand ? noHandFrames : warnFrames);
    if (_streak >= need) {
      final cur = state.value;
      if (!cur.ready || cur.issue != issue) {
        state.value = GuidanceState(issue);
      }
    }
  }

  void reset() {
    _candidate = null;
    _streak = 0;
    _darkSeen = false;
    state.value = GuidanceState.idle;
  }

  void dispose() => state.dispose();
}
