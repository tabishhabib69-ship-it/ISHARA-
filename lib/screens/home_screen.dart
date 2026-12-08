import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';
import '../core/prefs_keys.dart';
import '../widgets/custom_error_ui.dart';
import 'main_navigation.dart';
import 'notification_inbox_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  bool _isEnglish = true;
  int _learnedCount = 0;
  // Profile name + photo so the greeting reflects what the user set in Edit
  // Profile (reloaded each time the Home tab is re-entered).
  String? _profileName;
  String? _localPhotoPath;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulse;
  late AnimationController _entranceCtrl;

  static const _kLearnGoal = 36; // 26 letters + 10 numbers

  // Sign of the Day — cycles daily using day-of-year index
  static const _signOfDay = [
    {
      'label': 'A',
      'img': 'assets/signs/a.png',
      'tip': 'Fist with thumb resting on side of index finger'
    },
    {
      'label': 'B',
      'img': 'assets/signs/b.png',
      'tip': 'Four fingers together pointing up, thumb tucked'
    },
    {
      'label': 'Hello',
      'img': 'assets/signs/hello.png',
      'tip': 'Open hand, palm out, move away from forehead'
    },
    {
      'label': 'Thank You',
      'img': 'assets/signs/thankyou.png',
      'tip': 'Flat hand from chin moves forward and down'
    },
    {
      'label': 'Please',
      'img': 'assets/signs/please.png',
      'tip': 'Flat hand on chest, circular motion'
    },
    {
      'label': 'Help',
      'img': 'assets/signs/help.png',
      'tip': 'Thumbs up lifted by open palm'
    },
    {
      'label': 'Stop',
      'img': 'assets/signs/stop.png',
      'tip': 'Flat hand chops down onto open palm'
    },
  ];

  Map<String, Object> get _todaySign {
    final idx =
        DateTime.now().difference(DateTime(DateTime.now().year)).inDays %
            _signOfDay.length;
    return _signOfDay[idx];
  }

  @override
  void initState() {
    super.initState();
    _pulseCtrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..repeat(reverse: true);
    _pulse = Tween<double>(begin: 1.0, end: 1.05)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
    _entranceCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1100))
      ..forward();
    _loadProgress();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(PrefsKeys.localPhotoPath);
    String? name;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists) name = (doc.data()?['name'] as String?)?.trim();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _profileName = (name != null && name.isNotEmpty) ? name : null;
      _localPhotoPath = (path != null && File(path).existsSync()) ? path : null;
    });
  }

  Future<void> _loadProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final learned = prefs.getStringList('signora_learned_signs') ?? [];
    if (mounted) setState(() => _learnedCount = learned.length);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _entranceCtrl.dispose();
    super.dispose();
  }

  void _switchTab(int i) =>
      context.findAncestorStateOfType<MainNavigationState>()?.switchTab(i);

  // Staggered fade + slide-up entrance for each section.
  Widget _entrance(int index, Widget child) {
    final start = (index * 0.1).clamp(0.0, 0.8);
    final anim = CurvedAnimation(
      parent: _entranceCtrl,
      curve: Interval(start, (start + 0.55).clamp(0.0, 1.0),
          curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (_, c) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
            offset: Offset(0, 26 * (1 - anim.value)), child: c),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = FirebaseAuth.instance.currentUser;
    final isGuest = user?.isAnonymous ?? false;
    // Prefer the name the user saved in Edit Profile (works for guests too).
    final fullName = _profileName ??
        (isGuest
            ? 'Guest'
            : (user?.displayName ?? user?.email?.split('@').first ?? 'there'));
    final firstName = fullName.split(' ').first;
    final initial = firstName.isNotEmpty ? firstName[0].toUpperCase() : 'S';

    const bg = Colors.transparent;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
          bottom: false,
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 110),
            children: [
              _entrance(0, _buildHeader(isDark, firstName, initial)),
              const SizedBox(height: 24),
              _entrance(1, _buildStatsCard(isDark)),
              const SizedBox(height: 22),
              _entrance(2, _buildTranslateHero(isDark)),
              const SizedBox(height: 22),
              _entrance(3, _buildProgressCard(isDark)),
              const SizedBox(height: 26),
              _entrance(
                  4,
                  _buildSectionHeader(
                      isDark, 'Sign of the Day', Icons.auto_awesome_rounded)),
              const SizedBox(height: 12),
              _entrance(5, _buildSignOfDay(isDark)),
              const SizedBox(height: 26),
              _entrance(6, _buildRecentHeader(isDark)),
              const SizedBox(height: 12),
              _entrance(7, _buildRecentList(isDark)),
            ],
          ),
        ),
    );
  }

  // ─── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader(bool isDark, String firstName, String initial) {
    final titleColor = isDark ? Colors.white : AppColors.darkBlue;
    final subColor = isDark ? Colors.white60 : AppColors.textLight;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.22),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child:
                  Image.asset('assets/icons/with_sign.png', fit: BoxFit.cover),
            ),
            const SizedBox(width: 11),
            Text(
              'Ishara',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: titleColor,
                fontFamily: 'Poppins',
                letterSpacing: -0.3,
              ),
            ),
            const Spacer(),
            _Pressable(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const NotificationInboxScreen()),
              ),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: glassFill(isDark),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(Icons.notifications_none_rounded,
                        color: titleColor, size: 22),
                    Positioned(
                      top: 12,
                      right: 13,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: isDark
                                  ? const Color(0xFF1A2427)
                                  : Colors.white,
                              width: 1.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Row(
          children: [
            _Pressable(
              onTap: () => _switchTab(4),
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: _localPhotoPath == null
                      ? const LinearGradient(
                          colors: [Color(0xFF3DB5A6), Color(0xFF23867A)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: _localPhotoPath != null
                    ? Image.file(File(_localPhotoPath!), fit: BoxFit.cover)
                    : Center(
                        child: Text(
                          initial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 23,
                            fontFamily: 'Poppins',
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hi, $firstName 👋',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: titleColor,
                      fontFamily: 'Poppins',
                      height: 1.1,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'What would you like to translate today?',
                    style: TextStyle(
                      fontSize: 13,
                      color: subColor,
                      fontFamily: 'Poppins',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ─── Unified stats card (premium, one card, dividers) ─────────────────────

  Widget _buildStatsCard(bool isDark) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      child: StreamBuilder<QuerySnapshot>(
        stream: _historyStatsStream(),
        builder: (context, snap) {
          final docs = snap.data?.docs ?? const [];
          return Row(
            children: [
              _stat(isDark, '$_learnedCount', 'Signs Learned',
                  Icons.school_rounded, AppColors.primary),
              _statDivider(isDark),
              _stat(isDark, '${docs.length}', 'Translations',
                  Icons.translate_rounded, AppColors.secondary),
              _statDivider(isDark),
              _stat(isDark, '${_dayStreak(docs)}', 'Day Streak',
                  Icons.local_fire_department_rounded, AppColors.accent),
            ],
          );
        },
      ),
    );
  }

  /// The user's saved translations (drives the Translations / Day Streak stats).
  Stream<QuerySnapshot>? _historyStatsStream() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('history')
        .snapshots();
  }

  /// Consecutive days, ending today (or yesterday), with at least one saved translation.
  int _dayStreak(List<QueryDocumentSnapshot> docs) {
    final days = <DateTime>{};
    for (final d in docs) {
      final ts = (d.data() as Map<String, dynamic>?)?['createdAt'];
      if (ts is Timestamp) {
        final t = ts.toDate();
        days.add(DateTime(t.year, t.month, t.day));
      }
    }
    final now = DateTime.now();
    var day = DateTime(now.year, now.month, now.day);
    if (!days.contains(day)) day = day.subtract(const Duration(days: 1));
    var streak = 0;
    while (days.contains(day)) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Widget _statDivider(bool isDark) => Container(
        width: 1,
        height: 46,
        color: isDark ? Colors.white12 : const Color(0xFFE3EEF0),
      );

  Widget _stat(
      bool isDark, String value, String label, IconData icon, Color accent) {
    return Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 18),
          ),
          const SizedBox(height: 9),
          Text(
            value,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w900,
              color: isDark ? Colors.white : AppColors.darkBlue,
              fontFamily: 'Poppins',
              height: 1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: isDark ? Colors.white54 : AppColors.textLight,
              fontFamily: 'Poppins',
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Translate hero (focal point) ─────────────────────────────────────────

  Widget _buildTranslateHero(bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.42),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            // Subtle top sheen (gives depth without decorative circles)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.10),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ScaleTransition(
                        scale: _pulse,
                        child: Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: Image.asset('assets/icons/with_sign.png',
                                fit: BoxFit.contain),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text(
                                  'AI Translation',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    fontFamily: 'Poppins',
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF4ADE80),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Text(
                                        'LIVE',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 8.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.6,
                                          fontFamily: 'Poppins',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'Real-time sign detection',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 12,
                                fontFamily: 'Poppins',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        _heroLangBtn('English', _isEnglish,
                            () => setState(() => _isEnglish = true)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(Icons.swap_horiz_rounded,
                              color: Colors.white.withValues(alpha: 0.75),
                              size: 18),
                        ),
                        _heroLangBtn(
                            'Urdu',
                            !_isEnglish,
                            () => CustomErrorUI.showSnackBar(context,
                                'Urdu (PSL) recognition is coming soon. Use English or Numbers for now.',
                                isError: false)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Pressable(
                    onTap: () => _switchTab(1),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.videocam_rounded,
                              color: AppColors.primary, size: 21),
                          SizedBox(width: 10),
                          Text(
                            'Start Translating',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w900,
                              fontSize: 15.5,
                              fontFamily: 'Poppins',
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded,
                              color: AppColors.primary, size: 18),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroLangBtn(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    )
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: active
                  ? AppColors.primary
                  : Colors.white.withValues(alpha: 0.9),
              fontWeight: active ? FontWeight.w800 : FontWeight.w500,
              fontSize: 13,
              fontFamily: 'Poppins',
            ),
          ),
        ),
      ),
    );
  }

  // ─── Section header + Sign of the Day ─────────────────────────────────────

  Widget _buildSectionHeader(bool isDark, String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: AppColors.secondary, size: 18),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : AppColors.darkBlue,
            fontFamily: 'Poppins',
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }

  // ─── Learning progress card (ring) ────────────────────────────────────────

  Widget _buildProgressCard(bool isDark) {
    final cardBg = glassFill(isDark);
    final learned = _learnedCount.clamp(0, _kLearnGoal);
    final pct = learned / _kLearnGoal;
    return _Pressable(
      onTap: () => _switchTab(3),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: isDark ? 0.0 : 0.06),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            SizedBox(
              width: 62,
              height: 62,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 62,
                    height: 62,
                    child: CircularProgressIndicator(
                      value: pct == 0 ? 0.02 : pct,
                      strokeWidth: 7,
                      strokeCap: StrokeCap.round,
                      backgroundColor:
                          isDark ? Colors.white12 : const Color(0xFFE0F3F1),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.primary),
                    ),
                  ),
                  Text(
                    '${(pct * 100).round()}%',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: isDark ? Colors.white : AppColors.darkBlue,
                      fontFamily: 'Poppins',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your Progress',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : AppColors.darkBlue,
                      fontFamily: 'Poppins',
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$learned of $_kLearnGoal signs learned',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white54 : AppColors.textLight,
                      fontFamily: 'Poppins',
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Text(
                        'Continue learning',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Poppins',
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded,
                          color: AppColors.primary, size: 14),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Recent translations ──────────────────────────────────────────────────

  Widget _buildRecentHeader(bool isDark) {
    return Row(
      children: [
        const Icon(Icons.history_rounded, color: AppColors.secondary, size: 18),
        const SizedBox(width: 8),
        Text(
          'Recent',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : AppColors.darkBlue,
            fontFamily: 'Poppins',
            letterSpacing: -0.2,
          ),
        ),
        const Spacer(),
        GestureDetector(
          onTap: () => _switchTab(2),
          child: const Text(
            'See all',
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              fontFamily: 'Poppins',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentList(bool isDark) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return _recentEmpty(isDark);
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('history')
          .orderBy('createdAt', descending: true)
          .limit(3)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const SizedBox(
            height: 70,
            child: Center(
                child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        final docs = snap.data!.docs;
        if (docs.isEmpty) return _recentEmpty(isDark);
        return Column(
          children: [
            for (final d in docs) _recentTile(isDark, d),
          ],
        );
      },
    );
  }

  Widget _recentTile(bool isDark, QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final text = (data['text'] as String?)?.trim() ?? '';
    final lang = (data['language'] as String?) ?? 'English';
    final ts = data['createdAt'];
    String time = '';
    if (ts is Timestamp) {
      final diff = DateTime.now().difference(ts.toDate());
      time = diff.inMinutes < 1
          ? 'now'
          : diff.inMinutes < 60
              ? '${diff.inMinutes}m'
              : diff.inHours < 24
                  ? '${diff.inHours}h'
                  : '${diff.inDays}d';
    }
    final initial = text.isNotEmpty ? text[0].toUpperCase() : '?';
    final cardBg = glassFill(isDark);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              initial,
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
                fontSize: 16,
                fontFamily: 'Poppins',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text.isEmpty ? '(empty)' : text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : AppColors.darkBlue,
                    fontFamily: 'Poppins',
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  time.isEmpty ? lang : '$lang · $time ago',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white38 : AppColors.textLight,
                    fontFamily: 'Poppins',
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.volume_up_rounded,
              color: AppColors.primary.withValues(alpha: 0.55), size: 19),
        ],
      ),
    );
  }

  Widget _recentEmpty(bool isDark) {
    final cardBg = glassFill(isDark);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(Icons.translate_rounded,
              color: AppColors.primary.withValues(alpha: 0.5), size: 30),
          const SizedBox(height: 10),
          Text(
            'No translations yet',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : AppColors.darkBlue,
              fontFamily: 'Poppins',
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Tap "Start Translating" to create your first one.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: isDark ? Colors.white54 : AppColors.textLight,
              fontFamily: 'Poppins',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignOfDay(bool isDark) {
    final sign = _todaySign;
    final cardBg = glassFill(isDark);

    return _Pressable(
      onTap: () => _switchTab(3),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: isDark ? 0.0 : 0.06),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.horizontal(left: Radius.circular(24)),
              child: Container(
                width: 116,
                height: 120,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [const Color(0xFF0F1517), const Color(0xFF131B1D)]
                        : [const Color(0xFFE0F3F1), const Color(0xFFF3F9FA)],
                  ),
                ),
                padding: const EdgeInsets.all(12),
                child: Image.asset(
                  sign['img'] as String,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.pan_tool_rounded,
                    size: 44,
                    color: AppColors.primary.withValues(alpha: 0.4),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF3DB5A6), Color(0xFF23867A)],
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            sign['label'] as String,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              fontFamily: 'Poppins',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'TODAY',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 9,
                              fontFamily: 'Poppins',
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      sign['tip'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : AppColors.textMedium,
                        fontFamily: 'Poppins',
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Row(
                      children: [
                        Text(
                          'Practice now',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Poppins',
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(Icons.arrow_forward_rounded,
                            color: AppColors.primary, size: 14),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Press-scale micro-interaction wrapper ───────────────────────────────────

class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _Pressable({required this.child, required this.onTap});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.96),
      onTapUp: (_) {
        setState(() => _scale = 1.0);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _scale = 1.0),
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
