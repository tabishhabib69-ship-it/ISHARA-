import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';
import '../core/prefs_keys.dart';
import '../services/translate_language.dart';
import '../services/tflite_service.dart';
import 'main_navigation.dart';
import 'notification_inbox_screen.dart';
import 'conversation_screen.dart';
import 'incoming_message_screen.dart';
import 'emergency_screen.dart';
import '../messaging/messaging_hub.dart';
import '../messaging/screens/messaging_entry.dart';
import '../messaging/widgets/common.dart' show CountBadge;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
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
              const SizedBox(height: 16),
              _entrance(2, _buildQuickAccess(isDark)),
              const SizedBox(height: 16),
              _entrance(
                  2,
                  _buildModeCard(
                    isDark,
                    icon: Icons.emergency_rounded,
                    title: 'Emergency Mode',
                    subtitle: 'Ready-made phrases to ask for help. Works offline',
                    screen: const EmergencyScreen(),
                    accent: const Color(0xFFFF5A5F),
                  )),
              const SizedBox(height: 16),
              _entrance(
                  2,
                  _buildModeCard(
                    isDark,
                    icon: Icons.forum_rounded,
                    title: 'Conversation Mode',
                    subtitle: 'Chat with hearing people: speech and sign',
                    screen: const ConversationScreen(),
                  )),
              const SizedBox(height: 16),
              _entrance(
                  2,
                  _buildModeCard(
                    isDark,
                    icon: Icons.chat_rounded,
                    title: 'Messages',
                    subtitle:
                        'Chat with your Ishara connections: type or sign',
                    onTap: () => openMessaging(context),
                    badge: MessagingHub.instance.unreadTotal,
                  )),
              const SizedBox(height: 16),
              _entrance(
                  2,
                  _buildModeCard(
                    isDark,
                    icon: Icons.mark_chat_unread_rounded,
                    title: 'Read a Message',
                    subtitle: 'Copy a WhatsApp message and paste it here to see it in signs',
                    screen: const IncomingMessageScreen(),
                  )),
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

  // ─── Quick access (History / Settings) ────────────────────────────────────

  Widget _buildQuickAccess(bool isDark) {
    Widget tile(IconData icon, Color tint, String title, String sub, int tab) {
      return Expanded(
        child: _Pressable(
          onTap: () => _switchTab(tab),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF141B2E).withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                  color: const Color(0xFFF4F5FF).withValues(alpha: 0.15)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tint.withValues(alpha: 0.35)),
                  ),
                  child: Icon(icon, color: tint, size: 21),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              color: Color(0xFFF4F5FF),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'Poppins')),
                      Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xFFBFC6E0),
                              fontSize: 11.5,
                              fontFamily: 'Poppins')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(Icons.history_rounded, AppColors.secondary, 'History',
            'Past translations', 2),
        const SizedBox(width: 12),
        tile(Icons.tune_rounded, AppColors.lavender, 'Settings',
            'Preferences', 4),
      ],
    );
  }

  // ─── Conversation mode entry ──────────────────────────────────────────────

  Widget _buildModeCard(bool isDark,
      {required IconData icon,
      required String title,
      required String subtitle,
      Widget? screen,
      VoidCallback? onTap,
      ValueNotifier<int>? badge,
      Color? accent}) {
    final titleColor = isDark ? Colors.white : AppColors.darkBlue;
    return GestureDetector(
      onTap: onTap ??
          () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => screen!)),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: glassFill(isDark),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
              color: accent?.withValues(alpha: 0.7) ?? glassRim(isDark),
              width: accent == null ? 1.2 : 1.6),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                  gradient: accent == null ? AppColors.heroGradient : null,
                  color: accent,
                  shape: BoxShape.circle),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'Poppins',
                          color: titleColor)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'Poppins',
                          color: isDark
                              ? Colors.white60
                              : AppColors.textMedium)),
                ],
              ),
            ),
            if (badge != null)
              ValueListenableBuilder<int>(
                valueListenable: badge,
                builder: (_, n, __) => n > 0
                    ? Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: CountBadge(count: n),
                      )
                    : const SizedBox.shrink(),
              ),
            Icon(Icons.arrow_forward_ios_rounded,
                size: 16, color: titleColor.withValues(alpha: 0.5)),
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
            Semantics(
              button: true,
              label: 'Messages',
              child: _Pressable(
                onTap: () => openMessaging(context),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: glassFill(isDark),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: isDark ? 0.25 : 0.05),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded,
                          color: titleColor, size: 21),
                      Positioned(
                        top: -4,
                        right: -6,
                        child: ValueListenableBuilder<int>(
                          valueListenable: MessagingHub.instance.unreadTotal,
                          builder: (_, n, __) => CountBadge(count: n),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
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
                                  ? const Color(0xFF141B2E)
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Assalam-o-Alaikum,',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.lavender,
                      fontFamily: 'Poppins',
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    firstName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                      fontFamily: 'Poppins',
                      height: 1.15,
                      letterSpacing: -0.2,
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
            const SizedBox(width: 14),
            _Pressable(
              onTap: () => _switchTab(4),
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: _localPhotoPath == null
                      ? const LinearGradient(
                          colors: [Color(0xFF7567F8), Color(0xFF5646D8)],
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
        color: isDark ? Colors.white12 : const Color(0xFF293044),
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
    return _Pressable(
      onTap: () => _switchTab(1),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              color: const Color(0xFF293044).withValues(alpha: 0.60),
              border: Border.all(
                  color: AppColors.lavender.withValues(alpha: 0.30)),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Column(
              children: [
                ScaleTransition(
                  scale: _pulse,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.primary.withValues(alpha: 0.35),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.5),
                              blurRadius: 30,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.button,
                          border: Border.all(
                              color: AppColors.lavender.withValues(alpha: 0.4)),
                        ),
                        child: const Icon(Icons.photo_camera_rounded,
                            color: Color(0xFFF4F5FF), size: 34),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Start Signing',
                  style: TextStyle(
                    color: Color(0xFFF4F5FF),
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'Poppins',
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Translate your sign gestures into words.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFFBFC6E0),
                    fontSize: 13.5,
                    fontFamily: 'Poppins',
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF004F57).withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: AppColors.secondary.withValues(alpha: 0.35)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                          radius: 4, backgroundColor: Color(0xFF75DCEB)),
                      SizedBox(width: 8),
                      Text('Camera Ready',
                          style: TextStyle(
                              color: Color(0xFFCFF8FF),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              fontFamily: 'Poppins')),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                ValueListenableBuilder<SignLanguage>(
                  valueListenable: selectedSignLanguage,
                  builder: (context, lang, _) => Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        _heroLangBtn('English', !lang.isUrduFamily,
                            () => selectedSignLanguage.value = SignLanguage.asl),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(Icons.swap_horiz_rounded,
                              color: Colors.white.withValues(alpha: 0.75),
                              size: 18),
                        ),
                        _heroLangBtn('Urdu', lang.isUrduFamily,
                            () => selectedSignLanguage.value = SignLanguage.psl),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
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
        Flexible(child: Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : AppColors.darkBlue,
            fontFamily: 'Poppins',
            letterSpacing: -0.2,
          ), overflow: TextOverflow.ellipsis, maxLines: 2)),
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
                          isDark ? Colors.white12 : const Color(0xFF2A3050),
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
                      Flexible(child: Text(
                        'Continue learning',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Poppins',
                        ), overflow: TextOverflow.ellipsis, maxLines: 2)),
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
                        ? [const Color(0xFF10172A), const Color(0xFF131B1D)]
                        : [const Color(0xFF2A3050), const Color(0xFF10172A)],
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
                        Flexible(
                          child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF7567F8), Color(0xFF5646D8)],
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            sign['label'] as String,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              fontFamily: 'Poppins',
                            ),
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
                        Flexible(child: Text(
                          'Practice now',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Poppins',
                          ), overflow: TextOverflow.ellipsis, maxLines: 2)),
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
