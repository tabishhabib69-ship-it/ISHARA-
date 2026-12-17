import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_lang.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';
import '../services/tflite_service.dart';
import 'learning_path_screen.dart';
import 'sign_detail_screen.dart';
import 'word_signs_tab.dart';

class SignLanguagePage extends StatefulWidget {
  const SignLanguagePage({super.key});

  @override
  State<SignLanguagePage> createState() => _SignLanguagePageState();
}

class _SignLanguagePageState extends State<SignLanguagePage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isASL = true;
  Set<String> _learnedSigns = {};
  int _featuredTab = 0; // 0 = Common Phrases, 1 = Emergency

  static const _prefKey = 'signora_learned_signs';

  final List<String> _aslLetters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('');
  final List<String> _numbers = List.generate(10, (i) => i.toString());

  final List<String> _pslLetters = [
    "ا", "ب", "پ", "ت", "ٹ", "ث", "ج", "چ", "ح", "خ",
    "د", "ڈ", "ذ", "ر", "ڑ", "ز", "ژ", "س", "ش", "ص",
    "ض", "ط", "ظ", "ع", "غ", "ف", "ق", "ک", "گ", "ل",
    "م", "ن", "و", "ہ", "ھ", "ء", "ی", "ے",
  ];

  final Map<String, String> _pslImages = {
    "ا": "aliph", "ب": "bay", "پ": "pay", "ت": "tay",
    "ٹ": "tayy", "ث": "thay", "ج": "jeem", "چ": "chay",
    "ح": "hay", "خ": "khay", "د": "daal", "ڈ": "daall",
    "ذ": "dhaal", "ر": "ray", "ڑ": "aray", "ز": "zay",
    "ژ": "djay", "س": "seen", "ش": "sheen", "ص": "suaad",
    "ض": "dhuaad", "ط": "toayn", "ظ": "zoe", "ع": "ain",
    "غ": "ghain", "ف": "fay", "ق": "quaaf", "ک": "kaaf",
    "گ": "gaaf", "ل": "laam", "م": "meem", "ن": "noon",
    "و": "vao", "ہ": "hayy", "ھ": "hayy", "ء": "hamza",
    "ی": "chotiyeh", "ے": "bari",
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadProgress();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _tts.stop();
    super.dispose();
  }

  Future<void> _loadProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_prefKey) ?? [];
    if (mounted) setState(() => _learnedSigns = saved.toSet());
  }

  Future<void> _saveProgress() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefKey, _learnedSigns.toList());
  }

  String? _imagePath(String label, {bool isNumber = false, bool isPSL = false}) {
    if (isPSL) {
      final name = _pslImages[label];
      return name != null ? 'assets/signs/$name.png' : null;
    }
    if (isNumber) return 'assets/signs/$label.png';
    return 'assets/signs/${label.toLowerCase()}.png';
  }

  List<String> get _currentLetters => _isASL ? _aslLetters : _pslLetters;

  int _learnedInSet(List<String> items) =>
      items.where(_learnedSigns.contains).length;

  Future<void> _openDetail(
    List<String> items,
    int index,
    String? Function(String) imagePathFn,
    SignLanguage language,
  ) async {
    final entries = [
      for (final label in items) SignEntry(label, imagePathFn(label)),
    ];
    final result = await Navigator.push<Set<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => SignDetailScreen(
          signs: entries,
          initialIndex: index,
          learnedSigns: _learnedSigns,
          language: language,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _learnedSigns = result);
    _saveProgress();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Sign Language', 'اشاروں کی زبان'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: isDark ? Colors.white : AppColors.darkBlue,
                      fontFamily: 'Poppins',
                    ),
                  ),
                  Text(
                    tr('Learn at your own pace', 'اپنی رفتار سے سیکھیں'),
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white54 : AppColors.textLight,
                      fontFamily: 'Poppins',
                    ),
                  ),
                ],
              ),
              const Spacer(),
              // Language toggle — both options always visible so purpose is obvious
              Container(
                decoration: BoxDecoration(
                  color: glassFill(isDark),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isDark ? Colors.white12 : const Color(0xFF293044),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _langToggleTab('EN', isActive: _isASL, isDark: isDark,
                        onTap: () => setState(() => _isASL = true)),
                    _langToggleTab('اردو', isActive: !_isASL, isDark: isDark,
                        onTap: () => setState(() => _isASL = false)),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: AppColors.primary,
          unselectedLabelColor: isDark ? Colors.white54 : AppColors.textLight,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelPadding: const EdgeInsets.symmetric(horizontal: 20),
          labelStyle: const TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
          unselectedLabelStyle: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 13,
          ),
          tabs: [
            Tab(text: tr('Alphabets', 'حروف')),
            Tab(text: tr('Numbers', 'اعداد')),
            Tab(text: tr('Words', 'الفاظ')),
          ],
        ),
      ),
      body: Column(children: [
        _buildPathEntry(isDark),
        Expanded(child: _tabs(isDark)),
      ]),
    );
  }

  Widget _buildPathEntry(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Semantics(
        button: true,
        label: 'Open My Learning Path',
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => LearningPathScreen(startPsl: !_isASL)),
            );
            _loadProgress(); // learned set may have changed over there
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              const Icon(Icons.route_rounded, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(tr('My Learning Path', 'میرا سیکھنے کا راستہ'),
                    style: TextStyle(
                        color: Colors.white,
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.w600,
                        fontSize: 13)),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _tabs(bool isDark) {
    return TabBarView(
        controller: _tabController,
        children: [
          _buildAlphabetsTab(isDark),
          _buildNumbersTab(isDark),
          WordSignsTab(isPsl: !_isASL, isDark: isDark),
        ],
    );
  }

  Widget _buildAlphabetsTab(bool isDark) {
    final letters = _currentLetters;
    final isPSL = !_isASL;
    final learned = _learnedInSet(letters);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildProgressCard(isDark, letters.length, learned),
          _sectionTitle(isDark, tr('Alphabet', 'حروف تہجی')),
          _buildSignGrid(
            isDark: isDark,
            items: letters,
            imagePathFn: (l) => _imagePath(l, isPSL: isPSL),
            language: isPSL ? SignLanguage.psl : SignLanguage.asl,
          ),
          _buildFeaturedSigns(isDark),
          const SizedBox(height: 120),
        ],
      ),
    );
  }

  Widget _buildNumbersTab(bool isDark) {
    final learned = _learnedInSet(_numbers);
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildProgressCard(isDark, _numbers.length, learned),
          _sectionTitle(isDark, tr('Numbers', 'اعداد')),
          _buildSignGrid(
            isDark: isDark,
            items: _numbers,
            imagePathFn: (n) => _imagePath(n, isNumber: true),
            language: SignLanguage.numbers,
          ),
          const SizedBox(height: 120),
        ],
      ),
    );
  }

  Widget _buildProgressCard(bool isDark, int total, int learned) {
    final progress = total == 0 ? 0.0 : learned / total;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: glassFill(isDark),
        borderRadius: BorderRadius.circular(20),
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Your Progress', 'آپ کی پیش رفت'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : AppColors.darkBlue,
                    fontFamily: 'Poppins',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('$learned of $total completed', '$total میں سے $learned مکمل'),
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : AppColors.textLight,
                    fontFamily: 'Poppins',
                  ),
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor:
                        isDark ? const Color(0xFF10172A) : AppColors.background,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(AppColors.primary),
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: CircularProgressIndicator(
                  value: progress,
                  backgroundColor: AppColors.primary
                      .withValues(alpha: isDark ? 0.25 : 0.15),
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(AppColors.primary),
                  strokeWidth: 6,
                  strokeCap: StrokeCap.round,
                ),
              ),
              Text(
                "${(progress * 100).toInt()}%",
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                  fontFamily: 'Poppins',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _langToggleTab(String label,
      {required bool isActive, required bool isDark, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          boxShadow: isActive
              ? [BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                )]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: isActive
                ? Colors.white
                : (isDark ? Colors.white54 : AppColors.textLight),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(bool isDark, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white : AppColors.darkBlue,
          fontFamily: 'Poppins',
        ),
      ),
    );
  }

  Widget _buildSignGrid({
    required bool isDark,
    required List<String> items,
    required String? Function(String) imagePathFn,
    required SignLanguage language,
  }) {
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        childAspectRatio: 0.82,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final label = items[index];
        final imgPath = imagePathFn(label);
        final isLearned = _learnedSigns.contains(label);
        return _buildSignCard(
          label: label,
          imagePath: imgPath,
          isLearned: isLearned,
          isDark: isDark,
          onTap: () => _openDetail(items, index, imagePathFn, language),
        );
      },
    );
  }

  Widget _buildSignCard({
    required String label,
    required String? imagePath,
    required bool isLearned,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: isLearned
            ? Border.all(color: Colors.green.shade400, width: 2)
            : Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : AppColors.primary.withValues(alpha: 0.08),
              ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.09),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Material(
          color: glassFill(isDark),
          child: InkWell(
            onTap: onTap,
            splashColor: AppColors.primary.withValues(alpha: 0.18),
            highlightColor: AppColors.primary.withValues(alpha: 0.08),
            child: Stack(
              children: [
                Column(
                  children: [
                    // Sign image — CONTAIN so the whole hand is always visible
                    // (never cropped). White backdrop keeps it crisp.
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        color: isDark
                            ? const Color(0xFF10172A)
                            : const Color(0xFF141B2E),
                        padding: const EdgeInsets.all(7),
                        child: imagePath != null
                            ? Image.asset(
                                imagePath,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.high,
                                isAntiAlias: true,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.pan_tool_rounded,
                                  color: AppColors.primary.withValues(alpha: 0.4),
                                  size: 28,
                                ),
                              )
                            : Icon(
                                Icons.pan_tool_rounded,
                                color: AppColors.primary.withValues(alpha: 0.4),
                                size: 28,
                              ),
                      ),
                    ),
                    // Label strip
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: isLearned
                            ? Colors.green.withValues(alpha: isDark ? 0.20 : 0.10)
                            : (isDark
                                ? const Color(0xFF293044)
                                : const Color(0xFF293044)),
                      ),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: isLearned
                              ? Colors.green.shade600
                              // The strip is dark in both themes, so the
                              // label must always be light.
                              : Colors.white,
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ),
                  ],
                ),

                // Learned check badge
                if (isLearned)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 10,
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

  static const _phraseNamesUr = {
    'Hello': 'ہیلو',
    'Thank You': 'شکریہ',
    'Please': 'براہ کرم',
    'Sorry': 'معذرت',
    'Help': 'مدد',
    'Help!': 'مدد!',
    'Stop': 'رکو',
    'Doctor': 'ڈاکٹر',
    'Police': 'پولیس',
    'Fire': 'آگ',
  };

  static const _phraseStepsUr = {
    'Hello': 'ایک سیدھا ہاتھ، انگلیاں جوڑ کر، ماتھے کی ایک طرف رکھیں۔ پھر اسے سر سے باہر کی طرف ہٹائیں، جیسے ہلکا سا سلام کر رہے ہوں۔',
    'Thank You': 'سیدھے ہاتھ کی انگلیوں کے سرے ٹھوڑی سے لگائیں، پھر ہاتھ کو سامنے والے کی طرف آگے اور ذرا نیچے لے جائیں۔',
    'Please': 'سیدھا ہاتھ سینے کے بیچ میں رکھیں اور اسے چھوٹے دائرے میں گھمائیں۔',
    'Sorry': 'انگوٹھا ایک طرف رکھ کر مٹھی بنائیں اور سینے کے بیچ میں دائرے میں رگڑیں۔',
    'Help': 'انگوٹھا اوپر کر کے مٹھی بنائیں، اسے دوسرے ہاتھ کی سیدھی ہتھیلی پر رکھیں، پھر دونوں ہاتھ ایک ساتھ اوپر اٹھائیں۔',
    'Help!': 'انگوٹھا اوپر کر کے مٹھی بنائیں، اسے دوسرے ہاتھ کی سیدھی ہتھیلی پر رکھیں، پھر دونوں ہاتھ ایک ساتھ اوپر اٹھائیں — ہنگامی صورت دکھانے کے لیے اسے تیزی سے دہرائیں۔',
    'Stop': 'ایک ہاتھ سیدھا، ہتھیلی اوپر رکھیں۔ دوسرے سیدھے ہاتھ کا کنارہ اس پر تیزی سے نیچے لائیں، جیسے چوٹ مار رہے ہوں۔',
    'Doctor': 'اپنی انگلیوں کے سرے دوسری کلائی کے اندرونی حصے پر، جہاں نبض دیکھتے ہیں، دو بار تھپتھپائیں۔',
    'Police': 'ہاتھ سے "C" کی شکل بنائیں اور اسے سینے کے بائیں طرف، جہاں بیج لگایا جاتا ہے، تھپتھپائیں۔',
    'Fire': 'دونوں ہاتھ سامنے رکھیں، ہتھیلیاں اوپر اور انگلیاں کھلی ہوئی۔ انگلیاں ہلاتے ہوئے ہاتھ اوپر اٹھائیں، جیسے شعلے اٹھ رہے ہوں۔',
  };

  // How to make each featured ASL sign, shown in its dialog.
  static const _phraseSteps = {
    'Hello': 'Hold a flat hand, fingers together, at the side of your forehead. Move it outward, away from your head, like a small salute.',
    'Thank You': 'Touch the fingertips of a flat hand to your chin, then move the hand forward and slightly down toward the person.',
    'Please': 'Place a flat hand on the centre of your chest and move it in a small circle.',
    'Sorry': 'Make a fist with your thumb at the side and rub it in a circle on the centre of your chest.',
    'Help': 'Make a thumbs-up, rest it on the flat palm of your other hand, then lift both hands up together.',
    'Help!': 'Make a thumbs-up, rest it on the flat palm of your other hand, then lift both hands up together — repeat quickly to show urgency.',
    'Stop': 'Hold one hand flat, palm up. Bring the edge of your other flat hand down sharply onto it, like a chop.',
    'Doctor': 'Tap your fingertips twice on the inside of your other wrist, where you would check a pulse.',
    'Police': 'Make a "C" shape with your hand and tap it on the left side of your chest, where a badge is worn.',
    'Fire': 'Hold both hands in front of you, palms up and fingers spread. Wiggle your fingers while moving your hands up, like rising flames.',
  };

  final FlutterTts _tts = FlutterTts();

  Future<void> _speakPhrase(String phrase) async {
    try {
      await _tts.stop();
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.5);
      await _tts.speak(phrase.replaceAll('!', ''));
    } catch (_) {/* never crash on TTS */}
  }

  static const _phraseImages = {
    'Hello': 'assets/signs/hello.png',
    'Thank You': 'assets/signs/thankyou.png',
    'Please': 'assets/signs/please.png',
    'Sorry': 'assets/signs/sorry.png',
    'Help': 'assets/signs/help.png',
    'Help!': 'assets/signs/help.png',
    'Stop': 'assets/signs/stop.png',
    'Doctor': 'assets/signs/doctor.png',
    'Police': 'assets/signs/police.png',
    'Fire': 'assets/signs/fire.jpeg',
  };

  Widget _buildFeaturedSigns(bool isDark) {
    const commonPhrases = [
      {'label': 'Hello', 'icon': Icons.waving_hand_rounded, 'color': 0xFF3B82F6},
      {'label': 'Thank You', 'icon': Icons.favorite_rounded, 'color': 0xFFEC4899},
      {'label': 'Please', 'icon': Icons.pan_tool_rounded, 'color': 0xFF8B5CF6},
      {'label': 'Sorry', 'icon': Icons.sentiment_dissatisfied_rounded, 'color': 0xFFF59E0B},
      {'label': 'Help', 'icon': Icons.support_rounded, 'color': 0xFF10B981},
    ];
    const emergencySigns = [
      {'label': 'Help!', 'icon': Icons.emergency_rounded, 'color': 0xFFEF4444},
      {'label': 'Stop', 'icon': Icons.back_hand_rounded, 'color': 0xFFF97316},
      {'label': 'Doctor', 'icon': Icons.medical_services_rounded, 'color': 0xFF06B6D4},
      {'label': 'Police', 'icon': Icons.local_police_rounded, 'color': 0xFF1D4ED8},
      {'label': 'Fire', 'icon': Icons.local_fire_department_rounded, 'color': 0xFFDC2626},
    ];

    final items = _featuredTab == 0 ? commonPhrases : emergencySigns;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 14),
          child: Row(
            children: [
              Text(
                tr('Featured Signs', 'نمایاں اشارے'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.darkBlue,
                  fontFamily: 'Poppins',
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tr('TUTORIALS', 'سبق'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                    fontFamily: 'Poppins',
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        // Category tabs
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          child: Row(
            children: [
              _featuredTabChip(tr('Common Phrases', 'عام جملے'), 0, isDark),
              const SizedBox(width: 10),
              _featuredTabChip(tr('Emergency', 'ایمرجنسی'), 1, isDark),
            ],
          ),
        ),
        // Cards
        SizedBox(
          height: 170,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final color = Color(item['color'] as int);
              final label = item['label'] as String;
              final imgPath = _phraseImages[label];
              return GestureDetector(
                onTap: () => _showFeaturedDialog(isDark, item, imgPath),
                child: Container(
                  width: 130,
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                    color: glassFill(isDark),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                          child: imgPath != null
                              ? Image.asset(
                                  imgPath,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.high,
                                  isAntiAlias: true,
                                  errorBuilder: (_, __, ___) => Center(child: _phraseIcon(color, item['icon'] as IconData)),
                                )
                              : Center(child: _phraseIcon(color, item['icon'] as IconData)),
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF10172A) : AppColors.background,
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
                        ),
                        child: Text(
                          tr(label, _phraseNamesUr[label] ?? label),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: isDark ? Colors.white : AppColors.darkBlue,
                            fontFamily: 'Poppins',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _phraseIcon(Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
      child: Icon(icon, color: color, size: 28),
    );
  }

  Widget _featuredTabChip(String label, int tabIndex, bool isDark) {
    final isSelected = _featuredTab == tabIndex;
    return GestureDetector(
      onTap: () => setState(() => _featuredTab = tabIndex),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : (glassFill(isDark)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.primary : (isDark ? Colors.white24 : Colors.grey.shade200),
          ),
          boxShadow: isSelected
              ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 3))]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : (isDark ? Colors.white60 : AppColors.textMedium),
            fontFamily: 'Poppins',
          ),
        ),
      ),
    );
  }

  void _showFeaturedDialog(bool isDark, Map<String, Object> item, String? imgPath) {
    final color = Color(item['color'] as int);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: isDark ? const Color(0xFF293044) : Colors.white,
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 120,
              height: 120,
              child: imgPath != null
                  ? Image.asset(
                      imgPath,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      isAntiAlias: true,
                      errorBuilder: (_, __, ___) => Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                        child: Icon(item['icon'] as IconData, color: color, size: 48),
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                      child: Icon(item['icon'] as IconData, color: color, size: 48),
                    ),
            ),
            const SizedBox(height: 16),
            Text(
              tr(item['label'] as String,
                  _phraseNamesUr[item['label']] ?? item['label'] as String),
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppColors.darkBlue, fontFamily: 'Poppins'),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.back_hand_rounded, color: color, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (isUrdu
                              ? _phraseStepsUr[item['label']]
                              : _phraseSteps[item['label']]) ??
                          '',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : AppColors.textMedium, fontFamily: 'Poppins', height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () => _speakPhrase(item['label'] as String),
              icon: Icon(Icons.volume_up_rounded, color: color),
              label: Text(tr('Speak "${item['label']}"', 'سنیں "${_phraseNamesUr[item['label']] ?? item['label']}"'),
                  style: TextStyle(color: color, fontWeight: FontWeight.w600, fontFamily: 'Poppins')),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () => Navigator.pop(context),
                child: Text(tr("Got it", "ٹھیک ہے"), style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
