import '../l10n/app_lang.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../learning/curriculum.dart';
import '../learning/learning_progress_service.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';
import 'sign_detail_screen.dart';

const _learnedKey = 'signora_learned_signs';
const _green = Color(0xFF2E9E5B);
const _red = Color(0xFFD64545);

/// Personalised Learning Path dashboard.
///
/// Everything here is rule-based: fixed levels, simple accuracy thresholds and
/// sorting over the user's own practice results. There is no AI/ML involved.
class LearningPathScreen extends StatefulWidget {
  final bool startPsl;
  const LearningPathScreen({super.key, this.startPsl = false});

  @override
  State<LearningPathScreen> createState() => _LearningPathScreenState();
}

class _LearningPathScreenState extends State<LearningPathScreen> {
  final _svc = LearningProgressService.instance;
  late PathLang _lang = widget.startPsl ? PathLang.psl : PathLang.asl;
  Set<String> _learned = {};

  @override
  void initState() {
    super.initState();
    _svc.addListener(_onChange);
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _learned = (prefs.getStringList(_learnedKey) ?? []).toSet();
    if (mounted) setState(() {});
    await _svc.load();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _svc.removeListener(_onChange);
    super.dispose();
  }

  Future<void> _open(PathLang lang, List<String> list, String label) async {
    final idx = list.indexOf(label).clamp(0, list.length - 1);
    final result = await Navigator.push<Set<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => SignDetailScreen(
          signs: [
            for (final s in list) SignEntry(s, Curriculum.imagePath(lang, s))
          ],
          initialIndex: idx,
          learnedSigns: _learned,
          // Letters use the letter model; numbers use the number model.
          language: Curriculum.modelFor(lang, label),
        ),
      ),
    );
    if (result == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_learnedKey, result.toList());
    if (mounted) setState(() => _learned = result);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? Colors.white : AppColors.darkBlue;
    final sub = dark ? Colors.white60 : AppColors.textLight;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: WarmBackdrop(
        child: SafeArea(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              Row(children: [
                IconButton(
                  tooltip: tl('Back'),
                  icon: Icon(Icons.arrow_back_rounded, color: fg),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text('My Learning Path',
                      style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: fg)),
                ),
                _langToggle(dark),
              ]),
              const SizedBox(height: 8),
              _honestyNote(dark, sub),
              const SizedBox(height: 14),
              _continueCard(dark, fg, sub),
              _goalCard(dark, fg, sub),
              _statsRow(dark, fg, sub),
              _planCard(dark, fg, sub),
              _levelsCard(dark, fg, sub),
              _weakCard(dark, fg, sub),
            ],
          ),
        ),
      ),
    );
  }

  // ---- pieces --------------------------------------------------------------

  Widget _langToggle(bool dark) => Container(
        decoration: BoxDecoration(
          color: glassFill(dark),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: glassRim(dark)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final l in PathLang.values)
            GestureDetector(
              onTap: () => setState(() => _lang = l),
              child: Semantics(
                button: true,
                selected: _lang == l,
                label: '${l.title} path',
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: _lang == l ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(l.title,
                      style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          color: _lang == l
                              ? Colors.white
                              : (dark ? Colors.white70 : AppColors.darkBlue))),
                ),
              ),
            ),
        ]),
      );

  Widget _honestyNote(bool dark, Color sub) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.rule_rounded, size: 16, color: sub),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Rule-based plan: built from your own practice results using '
              'simple accuracy rules. It is not AI.',
              style: TextStyle(fontFamily: 'Poppins', fontSize: 11, color: sub),
            ),
          ),
        ],
      );

  Widget _card(Widget child, {String? title, Widget? trailing, bool dark = false, Color? fg}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Expanded(
                    child: Text(title,
                        style: TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: fg)),
                  ),
                  if (trailing != null) trailing,
                ]),
              ),
            child,
          ],
        ),
      ),
    );
  }

  Widget _continueCard(bool dark, Color fg, Color sub) {
    final all = Curriculum.all(_lang);
    final saved = _svc.lastByLang[_lang.code];
    final has = saved != null && all.contains(saved);
    final target = has
        ? (_lang, saved)
        : (_lang, all.firstWhere((s) => !_learned.contains(s),
            orElse: () => all.first));
    return _card(
      dark: dark,
      fg: fg,
      Semantics(
        button: true,
        label: has
            ? 'Continue from last lesson, ${target.$2}'
            : 'Start learning, ${target.$2}',
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _open(target.$1, Curriculum.all(target.$1), target.$2),
          child: Row(children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: AppColors.heroGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: Text(target.$2,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(has ? 'Continue from last lesson' : 'Start your path',
                      style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: fg)),
                  Text('${target.$1.title} · sign "${target.$2}"',
                      style: TextStyle(
                          fontFamily: 'Poppins', fontSize: 12, color: sub)),
                ],
              ),
            ),
            Icon(Icons.play_circle_fill_rounded,
                color: AppColors.primary, size: 36),
          ]),
        ),
      ),
    );
  }

  Widget _goalCard(bool dark, Color fg, Color sub) {
    final goal = _svc.dailyGoal;
    final done = _svc.correctSignsToday();
    final p = (done / goal).clamp(0.0, 1.0);
    return _card(
      dark: dark,
      fg: fg,
      title: 'Daily goal',
      trailing: PopupMenuButton<int>(
        tooltip: tl('Change daily goal'),
        icon: Icon(Icons.tune_rounded, color: sub, size: 20),
        onSelected: _svc.setDailyGoal,
        itemBuilder: (_) => [
          for (final g in const [3, 5, 10, 15])
            PopupMenuItem(value: g, child: Text('$g signs a day')),
        ],
      ),
      Semantics(
        label: 'Daily goal: $done of $goal signs practised correctly today',
        child: Row(children: [
          SizedBox(
            width: 72,
            height: 72,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: p,
                  strokeWidth: 8,
                  strokeCap: StrokeCap.round,
                  backgroundColor:
                      AppColors.primary.withValues(alpha: dark ? 0.25 : 0.15),
                  valueColor: AlwaysStoppedAnimation(
                      p >= 1 ? _green : AppColors.primary),
                ),
              ),
              Text('$done/$goal',
                  style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w800,
                      color: fg)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              done >= goal
                  ? 'Goal reached today. Great work!'
                  : 'Get ${goal - done} more sign${goal - done == 1 ? '' : 's'} right in Practice to reach today\'s goal.',
              style: TextStyle(fontFamily: 'Poppins', fontSize: 12.5, color: sub),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _statsRow(bool dark, Color fg, Color sub) {
    final all = Curriculum.all(_lang);
    final learned = all.where(_learned.contains).length;
    final acc = _svc.accuracy(_lang);
    final att = _svc.totalAttempts(_lang);
    Widget tile(String v, String l) => Expanded(
          child: Column(children: [
            FittedBox(
              child: Text(v,
                  style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                      color: fg)),
            ),
            Text(l,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Poppins', fontSize: 11, color: sub)),
          ]),
        );
    return _card(
      dark: dark,
      fg: fg,
      Row(children: [
        tile('$learned/${all.length}', 'Signs learned'),
        tile(acc == null ? '–' : '${(acc * 100).round()}%', 'Accuracy'),
        tile('$att', 'Attempts'),
      ]),
    );
  }

  Widget _planCard(bool dark, Color fg, Color sub) {
    final plan = PathEngine.dailyPlan(
      lang: _lang,
      stats: _svc.stats,
      learned: _learned,
      doneToday: _svc.doneToday(),
      now: DateTime.now(),
    );
    String why(PlanReason r) => switch (r) {
          PlanReason.weak => 'Revision: often wrong',
          PlanReason.newSign => 'New sign',
          PlanReason.review => 'Refresh: no recent practice',
        };
    Color col(PlanReason r) => switch (r) {
          PlanReason.weak => _red,
          PlanReason.newSign => AppColors.primary,
          PlanReason.review => const Color(0xFFE0A100),
        };
    return _card(
      dark: dark,
      fg: fg,
      title: "Today's practice plan",
      plan.isEmpty
          ? Text('Nothing to practise. You have covered every sign!',
              style: TextStyle(fontFamily: 'Poppins', fontSize: 12.5, color: sub))
          : Column(children: [
              for (final it in plan)
                Semantics(
                  button: true,
                  label:
                      '${it.label}, ${why(it.reason)}${it.done ? ', done today' : ''}',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _open(_lang, Curriculum.all(_lang), it.label),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: col(it.reason).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(it.label,
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  color: col(it.reason))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(why(it.reason),
                              style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 12.5,
                                  color: fg)),
                        ),
                        Icon(
                            it.done
                                ? Icons.check_circle_rounded
                                : Icons.chevron_right_rounded,
                            color: it.done ? _green : sub),
                      ]),
                    ),
                  ),
                ),
            ]),
    );
  }

  Widget _levelsCard(bool dark, Color fg, Color sub) {
    final cur = PathEngine.currentLevel(_lang, _learned);
    return _card(
      dark: dark,
      fg: fg,
      title: 'Levels',
      Column(children: [
        for (final lv in Curriculum.levels(_lang))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Semantics(
              label:
                  '${lv.title}, ${lv.signs.where(_learned.contains).length} of ${lv.signs.length} learned',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _open(_lang, lv.signs, lv.signs.first),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(child: Text(lv.title,
                              style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: fg), overflow: TextOverflow.ellipsis, maxLines: 2)),
                          if (lv.id == cur)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text('Current',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontFamily: 'Poppins')),
                            ),
                        ]),
                        Text(lv.blurb,
                            style: TextStyle(
                                fontFamily: 'Poppins', fontSize: 11, color: sub)),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            minHeight: 7,
                            value: lv.signs.where(_learned.contains).length /
                                lv.signs.length,
                            backgroundColor: AppColors.primary
                                .withValues(alpha: dark ? 0.25 : 0.15),
                            valueColor:
                                const AlwaysStoppedAnimation(AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                      '${lv.signs.where(_learned.contains).length}/${lv.signs.length}',
                      style: TextStyle(
                          fontFamily: 'Poppins', fontSize: 12, color: sub)),
                ]),
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
              'A level is complete at ${(PathEngine.masteredLevelRatio * 100).round()}% of its signs learned.',
              style: TextStyle(fontFamily: 'Poppins', fontSize: 10.5, color: sub)),
        ),
      ]),
    );
  }

  Widget _weakCard(bool dark, Color fg, Color sub) {
    final weak = PathEngine.weakSigns(_svc.stats, _lang);
    return _card(
      dark: dark,
      fg: fg,
      title: 'Signs to revise',
      weak.isEmpty
          ? Text(
              'No problem signs yet. A sign shows up here after at least '
              '${PathEngine.weakMinAttempts} attempts with under '
              '${(PathEngine.weakMaxAccuracy * 100).round()}% correct.',
              style: TextStyle(fontFamily: 'Poppins', fontSize: 12, color: sub))
          : Wrap(spacing: 10, runSpacing: 10, children: [
              for (final w in weak)
                Builder(builder: (_) {
                  final s = _svc.statFor(_lang, w)!;
                  return Semantics(
                    button: true,
                    label:
                        '$w, ${s.correct} correct, ${s.wrong} wrong. Tap to revise',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _open(_lang, Curriculum.all(_lang), w),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: _red.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _red.withValues(alpha: 0.4)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(w,
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 20,
                                  color: fg)),
                          const SizedBox(width: 8),
                          Text('${s.correct}✓  ${s.wrong}✗',
                              style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 11,
                                  color: sub)),
                        ]),
                      ),
                    ),
                  );
                }),
            ]),
    );
  }
}
