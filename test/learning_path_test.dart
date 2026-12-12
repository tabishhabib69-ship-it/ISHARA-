import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:Signora/learning/curriculum.dart';
import 'package:Signora/learning/learning_progress_service.dart';

void main() {
  final svc = LearningProgressService.instance;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    svc.resetForTest();
  });

  test('curriculum covers every sign exactly once in 3 levels', () {
    for (final l in PathLang.values) {
      final lv = Curriculum.levels(l);
      expect(lv.length, 3);
      final all = Curriculum.all(l);
      expect(all.toSet().length, all.length);
    }
    expect(Curriculum.all(PathLang.asl).length, 36);
    expect(Curriculum.all(PathLang.psl).length, 38);
  });

  test('records correct/wrong per sign and accuracy', () async {
    await svc.recordAttempt(PathLang.asl, 'B', correct: false);
    await svc.recordAttempt(PathLang.asl, 'B', correct: false);
    await svc.recordAttempt(PathLang.asl, 'B', correct: true);
    await svc.recordAttempt(PathLang.asl, 'A', correct: true);
    final b = svc.statFor(PathLang.asl, 'B')!;
    expect((b.correct, b.wrong), (1, 2));
    expect(svc.accuracy(PathLang.asl), closeTo(0.5, 1e-9));
    expect(svc.accuracy(PathLang.psl), isNull);
    expect(svc.correctSignsToday(), 2);
  });

  test('weak signs need 2+ attempts and <70% accuracy, worst first', () {
    final stats = {
      'asl:B': SignStat(correct: 1, wrong: 3),
      'asl:C': SignStat(correct: 0, wrong: 1), // too few attempts
      'asl:D': SignStat(correct: 9, wrong: 1), // accurate
      'asl:E': SignStat(correct: 1, wrong: 1),
    };
    expect(PathEngine.weakSigns(stats, PathLang.asl), ['B', 'E']);
  });

  test('daily plan: weak first, then new, then stale review', () {
    final now = DateTime(2026, 1, 20);
    final old = now.subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    final plan = PathEngine.dailyPlan(
      lang: PathLang.asl,
      stats: {
        'asl:B': SignStat(correct: 0, wrong: 3, lastAt: now.millisecondsSinceEpoch),
        'asl:A': SignStat(correct: 5, wrong: 0, lastAt: old),
      },
      learned: {'A'},
      doneToday: {'asl:B'},
      now: now,
    );
    expect(plan.first.label, 'B');
    expect(plan.first.reason, PlanReason.weak);
    expect(plan.first.done, isTrue);
    expect(plan.where((p) => p.reason == PlanReason.newSign).length, 2);
    expect(plan.any((p) => p.label == 'A' && p.reason == PlanReason.review),
        isTrue);
    expect(plan.length <= 6, isTrue);
  });

  test('current level advances at 80% learned', () {
    final beginner = Curriculum.levels(PathLang.asl).first.signs;
    expect(PathEngine.currentLevel(PathLang.asl, {}), LevelId.beginner);
    expect(PathEngine.currentLevel(PathLang.asl, beginner.toSet()),
        LevelId.intermediate);
  });

  test('guest data persists locally across reload', () async {
    await svc.recordAttempt(PathLang.psl, 'ا', correct: true);
    await svc.setDailyGoal(10);
    svc.resetForTest();
    await svc.load();
    expect(svc.statFor(PathLang.psl, 'ا')?.correct, 1);
    expect(svc.dailyGoal, 10);
    expect(svc.lastLabel, 'ا');
  });

  test('week series has 7 days, today last', () async {
    await svc.recordAttempt(PathLang.asl, 'A', correct: true);
    final s = svc.series(7);
    expect(s.length, 7);
    expect(s.last.attempts, 1);
  });

  test('last lesson is remembered per language', () async {
    await svc.setLastLesson(PathLang.asl, 'G');
    await svc.setLastLesson(PathLang.psl, 'ب');
    expect(svc.lastByLang['asl'], 'G');
    expect(svc.lastByLang['psl'], 'ب');
    svc.resetForTest();
    await svc.load();
    expect(svc.lastByLang['asl'], 'G');
    expect(svc.lastByLang['psl'], 'ب');
  });
}
