import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:Signora/services/camera_guidance.dart';

String frame(List<String> issues) => jsonEncode({
      'landmarks': [],
      'guidance': {'issues': issues, 'span': 0.4, 'brightness': 120},
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('priority: dark > outside > fingers > far', () {
    expect(CameraGuidanceController.pickIssue(['far', 'fingers']),
        GuidanceIssue.fingers);
    expect(CameraGuidanceController.pickIssue(['far', 'dark', 'outside']),
        GuidanceIssue.dark);
    expect(CameraGuidanceController.pickIssue([]), isNull);
  });

  test('turns green only after steady good frames', () {
    final c = CameraGuidanceController();
    c.onResult(frame([]));
    c.onResult(frame([]));
    expect(c.state.value.ready, isFalse);
    c.onResult(frame([]));
    expect(c.state.value.good, isTrue);
  });

  test('warning needs consecutive frames, a single bad frame is ignored', () {
    final c = CameraGuidanceController();
    for (var i = 0; i < 3; i++) {
      c.onResult(frame([]));
    }
    c.onResult(frame(['far']));
    expect(c.state.value.good, isTrue);
    for (var i = 0; i < 3; i++) {
      c.onResult(frame(['far']));
    }
    expect(c.state.value.issue, GuidanceIssue.far);
    expect(c.state.value.issue!.message, 'Move your hand closer.');
  });

  test('messages match the spec', () {
    expect(GuidanceIssue.outside.message, 'Keep your hand inside the frame.');
    expect(GuidanceIssue.dark.message, 'Improve lighting.');
    expect(GuidanceIssue.fingers.message, 'Keep your fingers visible.');
  });

  test('recovers to good when the problem is fixed', () {
    final c = CameraGuidanceController();
    for (var i = 0; i < 4; i++) {
      c.onResult(frame(['outside']));
    }
    expect(c.state.value.issue, GuidanceIssue.outside);
    for (var i = 0; i < 3; i++) {
      c.onResult(frame([]));
    }
    expect(c.state.value.good, isTrue);
  });
}
