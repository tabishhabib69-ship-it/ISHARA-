import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'curriculum.dart';

/// Correct / incorrect practice attempts for one sign.
class SignStat {
  int correct;
  int wrong;
  int lastAt; // epoch ms of the latest attempt
  SignStat({this.correct = 0, this.wrong = 0, this.lastAt = 0});

  int get attempts => correct + wrong;
  double get accuracy => attempts == 0 ? 0 : correct / attempts;

  Map<String, dynamic> toJson() => {'c': correct, 'w': wrong, 't': lastAt};
  factory SignStat.fromJson(Map m) => SignStat(
      correct: (m['c'] as num?)?.toInt() ?? 0,
      wrong: (m['w'] as num?)?.toInt() ?? 0,
      lastAt: (m['t'] as num?)?.toInt() ?? 0);
}

/// Practice activity for one calendar day.
class DayLog {
  int attempts;
  int correct;
  final Set<String> done; // "asl:A" keys answered correctly that day
  DayLog({this.attempts = 0, this.correct = 0, Set<String>? done})
      : done = done ?? {};

  Map<String, dynamic> toJson() =>
      {'a': attempts, 'c': correct, 'd': done.toList()};
  factory DayLog.fromJson(Map m) => DayLog(
      attempts: (m['a'] as num?)?.toInt() ?? 0,
      correct: (m['c'] as num?)?.toInt() ?? 0,
      done: {...((m['d'] as List?) ?? const []).map((e) => '$e')});
}

class PlanItem {
  final PathLang lang;
  final String label;
  final PlanReason reason;
  final bool done;
  const PlanItem(this.lang, this.label, this.reason, this.done);
}

enum PlanReason { weak, newSign, review }

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String signKey(PathLang l, String label) => '${l.code}:$label';

/// Rule-based engine (plain thresholds and sorting — no machine learning).
/// Pure functions so they can be unit-tested.
class PathEngine {
  static const weakMaxAccuracy = 0.7;
  static const weakMinAttempts = 2;
  static const reviewAfterDays = 7;
  static const masteredLevelRatio = 0.8;

  static bool isWeak(SignStat s) =>
      s.attempts >= weakMinAttempts && s.accuracy < weakMaxAccuracy;

  /// Frequently-wrong signs of [lang], worst first.
  static List<String> weakSigns(
      Map<String, SignStat> stats, PathLang lang) {
    final out = <MapEntry<String, SignStat>>[];
    for (final label in Curriculum.all(lang)) {
      final s = stats[signKey(lang, label)];
      if (s != null && isWeak(s)) out.add(MapEntry(label, s));
    }
    out.sort((a, b) {
      final c = b.value.wrong.compareTo(a.value.wrong);
      return c != 0 ? c : a.value.accuracy.compareTo(b.value.accuracy);
    });
    return [for (final e in out) e.key];
  }

  /// First level whose learned share is below [masteredLevelRatio].
  static LevelId currentLevel(PathLang lang, Set<String> learned) {
    for (final lv in Curriculum.levels(lang)) {
      final n = lv.signs.where(learned.contains).length;
      if (n < lv.signs.length * masteredLevelRatio) return lv.id;
    }
    return LevelId.advanced;
  }

  /// Today's practice list: up to 3 weak signs, then new signs from the
  /// current level, then stale learned signs to refresh; max [size].
  static List<PlanItem> dailyPlan({
    required PathLang lang,
    required Map<String, SignStat> stats,
    required Set<String> learned,
    required Set<String> doneToday,
    required DateTime now,
    int size = 6,
  }) {
    final items = <PlanItem>[];
    final used = <String>{};
    void add(String label, PlanReason r) {
      if (items.length >= size || !used.add(label)) return;
      items.add(PlanItem(
          lang, label, r, doneToday.contains(signKey(lang, label))));
    }

    for (final w in weakSigns(stats, lang).take(3)) {
      add(w, PlanReason.weak);
    }
    final cur = currentLevel(lang, learned);
    final level = Curriculum.levels(lang).firstWhere((l) => l.id == cur);
    var fresh = 0;
    for (final s in [...level.signs, ...Curriculum.all(lang)]) {
      if (fresh >= 2) break;
      if (!learned.contains(s) && !used.contains(s)) {
        add(s, PlanReason.newSign);
        fresh++;
      }
    }
    final cutoff =
        now.subtract(const Duration(days: reviewAfterDays)).millisecondsSinceEpoch;
    final stale = <String>[
      for (final s in Curriculum.all(lang))
        if (learned.contains(s) &&
            (stats[signKey(lang, s)]?.lastAt ?? 0) < cutoff)
          s
    ];
    for (final s in stale) {
      add(s, PlanReason.review);
    }
    return items;
  }
}

/// Stores practice results. Everyone gets a local copy (works offline, and is
/// the only copy for guests); signed-in non-guest users are also synced to
/// Firestore at users/{uid}/learning/progress.
class LearningProgressService extends ChangeNotifier {
  LearningProgressService._();
  static final LearningProgressService instance = LearningProgressService._();

  static const _localKey = 'signora_learning_progress_v1';
  static const keepDays = 120;

  final Map<String, SignStat> stats = {};
  final Map<String, DayLog> days = {};
  int dailyGoal = 5;
  String? lastLang; // PathLang code of the most recent lesson
  String? lastLabel;
  /// Last lesson per language code, so Continue can follow the ASL/PSL toggle.
  final Map<String, String> lastByLang = {};
  bool _loaded = false;
  String? _syncedUid;

  /// Signed-in with a real account (anonymous = guest).
  User? get _cloudUser {
    try {
      final u = FirebaseAuth.instance.currentUser;
      return (u == null || u.isAnonymous) ? null : u;
    } catch (_) {
      return null; // Firebase not initialised (tests)
    }
  }

  bool get usesCloud => _cloudUser != null;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!_loaded) {
      _loaded = true;
      final raw = prefs.getString(_localKey);
      if (raw != null) {
        try {
          _apply(jsonDecode(raw) as Map<String, dynamic>, merge: false);
        } catch (_) {}
      }
      notifyListeners();
    }
    final u = _cloudUser;
    if (u != null && _syncedUid != u.uid) {
      await _pullAndMerge(u);
    }
  }

  void _apply(Map<String, dynamic> m, {required bool merge}) {
    final s = (m['stats'] as Map?) ?? const {};
    s.forEach((k, v) {
      final inc = SignStat.fromJson(v as Map);
      final cur = stats[k];
      if (cur == null || !merge) {
        stats[k] = inc;
      } else {
        // Counters only grow, so the larger value is the newer one.
        cur.correct = cur.correct > inc.correct ? cur.correct : inc.correct;
        cur.wrong = cur.wrong > inc.wrong ? cur.wrong : inc.wrong;
        cur.lastAt = cur.lastAt > inc.lastAt ? cur.lastAt : inc.lastAt;
      }
    });
    final d = (m['days'] as Map?) ?? const {};
    d.forEach((k, v) {
      final inc = DayLog.fromJson(v as Map);
      final cur = days[k];
      if (cur == null || !merge) {
        days['$k'] = inc;
      } else {
        cur.attempts = cur.attempts > inc.attempts ? cur.attempts : inc.attempts;
        cur.correct = cur.correct > inc.correct ? cur.correct : inc.correct;
        cur.done.addAll(inc.done);
      }
    });
    if (!merge || m['lastLang'] != null) {
      lastLang ??= m['lastLang'] as String?;
      lastLabel ??= m['lastLabel'] as String?;
    }
    final lb = (m['lastBy'] as Map?) ?? const {};
    lb.forEach((k, v) => lastByLang.putIfAbsent('$k', () => '$v'));
    final lg = m['lastLang'] as String?;
    final ll = m['lastLabel'] as String?;
    if (lg != null && ll != null) lastByLang.putIfAbsent(lg, () => ll);
    final g = (m['goal'] as num?)?.toInt();
    if (g != null && !merge) dailyGoal = g;
  }

  Map<String, dynamic> _toMap() => {
        'stats': {for (final e in stats.entries) e.key: e.value.toJson()},
        'days': {for (final e in days.entries) e.key: e.value.toJson()},
        'goal': dailyGoal,
        'lastLang': lastLang,
        'lastLabel': lastLabel,
        'lastBy': lastByLang,
      };

  Future<void> _pullAndMerge(User u) async {
    try {
      final ref = FirebaseFirestore.instance
          .collection('users')
          .doc(u.uid)
          .collection('learning')
          .doc('progress');
      final snap = await ref.get().timeout(const Duration(seconds: 8));
      if (snap.exists) {
        final data = snap.data()!;
        _apply(data, merge: true);
        final g = (data['goal'] as num?)?.toInt();
        if (g != null) dailyGoal = g;
      }
      _syncedUid = u.uid;
      await _persist();
      notifyListeners();
    } catch (_) {
      // Offline: keep working from the local copy, retry on next load().
    }
  }

  Future<void> _persist() async {
    // Drop old days so the document stays small.
    final cutoff = dayKey(DateTime.now().subtract(const Duration(days: keepDays)));
    days.removeWhere((k, _) => k.compareTo(cutoff) < 0);
    final map = _toMap();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_localKey, jsonEncode(map));
    final u = _cloudUser;
    if (u != null) {
      // Not awaited on purpose: Firestore queues the write while offline.
      unawaited(FirebaseFirestore.instance
          .collection('users')
          .doc(u.uid)
          .collection('learning')
          .doc('progress')
          .set(map)
          .catchError((_) {}));
    }
  }

  Future<void> recordAttempt(PathLang lang, String label,
      {required bool correct, DateTime? now}) async {
    final t = now ?? DateTime.now();
    final key = signKey(lang, label);
    final s = stats.putIfAbsent(key, SignStat.new);
    correct ? s.correct++ : s.wrong++;
    s.lastAt = t.millisecondsSinceEpoch;
    final d = days.putIfAbsent(dayKey(t), DayLog.new);
    d.attempts++;
    if (correct) {
      d.correct++;
      d.done.add(key);
    }
    lastLang = lang.code;
    lastLabel = label;
    lastByLang[lang.code] = label;
    notifyListeners();
    await _persist();
  }

  Future<void> setLastLesson(PathLang lang, String label) async {
    if (lastByLang[lang.code] == label) return;
    lastLang = lang.code;
    lastLabel = label;
    lastByLang[lang.code] = label;
    notifyListeners();
    await _persist();
  }

  Future<void> setDailyGoal(int goal) async {
    dailyGoal = goal;
    notifyListeners();
    await _persist();
  }

  // ---- read helpers -------------------------------------------------------

  SignStat? statFor(PathLang l, String label) => stats[signKey(l, label)];

  Iterable<SignStat> _langStats(PathLang l) => stats.entries
      .where((e) => e.key.startsWith('${l.code}:'))
      .map((e) => e.value);

  int totalAttempts(PathLang l) =>
      _langStats(l).fold(0, (a, s) => a + s.attempts);

  /// Overall accuracy 0..1 over all attempts, or null with no attempts.
  double? accuracy(PathLang l) {
    final att = totalAttempts(l);
    if (att == 0) return null;
    return _langStats(l).fold(0, (a, s) => a + s.correct) / att;
  }

  /// Signs answered correctly today (all languages) — drives the daily goal.
  int correctSignsToday([DateTime? now]) =>
      days[dayKey(now ?? DateTime.now())]?.done.length ?? 0;

  Set<String> doneToday([DateTime? now]) =>
      days[dayKey(now ?? DateTime.now())]?.done ?? const {};

  /// Attempts per day for the last [n] days, oldest first.
  List<({DateTime day, int attempts, int correct})> series(int n,
      [DateTime? now]) {
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);
    return [
      for (var i = n - 1; i >= 0; i--)
        () {
          final d = today.subtract(Duration(days: i));
          final log = days[dayKey(d)];
          return (day: d, attempts: log?.attempts ?? 0, correct: log?.correct ?? 0);
        }()
    ];
  }

  @visibleForTesting
  void resetForTest() {
    stats.clear();
    days.clear();
    dailyGoal = 5;
    lastLang = null;
    lastLabel = null;
    lastByLang.clear();
    _loaded = false;
    _syncedUid = null;
  }
}
