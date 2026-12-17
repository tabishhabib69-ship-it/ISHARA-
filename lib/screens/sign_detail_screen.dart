import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../services/tflite_service.dart';
import '../theme/app_colors.dart';
import '../l10n/app_lang.dart';
import '../learning/curriculum.dart';
import '../learning/sign_aids.dart';
import '../learning/learning_progress_service.dart';
import 'practice_screen.dart';

/// A single browsable sign (label + optional image path).
class SignEntry {
  final String label;
  final String? imagePath;
  const SignEntry(this.label, this.imagePath);
}

/// Full-screen sign viewer that lets the user page through a list of signs
/// with left/right arrows instead of going back to the grid each time.
///
/// Pops with the updated [Set] of learned sign labels.
class SignDetailScreen extends StatefulWidget {
  final List<SignEntry> signs;
  final int initialIndex;
  final Set<String> learnedSigns;
  /// When set, a "Practice" button checks the user's sign with the camera.
  final SignLanguage? language;

  const SignDetailScreen({
    super.key,
    required this.signs,
    required this.initialIndex,
    required this.learnedSigns,
    this.language,
  });

  @override
  State<SignDetailScreen> createState() => _SignDetailScreenState();
}

class _SignDetailScreenState extends State<SignDetailScreen> {
  late int _index;
  late Set<String> _learned;

  static const _tipsEn = [
    'Hold your hand at chest height and keep fingers clearly visible.',
    'Face your palm toward the viewer for best recognition.',
    'Keep your wrist relaxed — tension changes the shape of the sign.',
    'Practice in front of a mirror to compare with the reference image.',
    'Repeat the sign slowly several times before speeding up.',
  ];
  static const _tipsUr = [
    'اپنا ہاتھ سینے کی اونچائی پر رکھیں اور انگلیاں صاف نظر آنے دیں۔',
    'بہتر پہچان کے لیے ہتھیلی کا رخ سامنے والے کی طرف رکھیں۔',
    'کلائی ڈھیلی رکھیں — کھنچاؤ سے اشارے کی شکل بدل جاتی ہے۔',
    'آئینے کے سامنے مشق کریں اور تصویر سے ملا کر دیکھیں۔',
    'پہلے اشارہ آہستہ کئی بار دہرائیں، پھر رفتار بڑھائیں۔',
  ];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.signs.length - 1);
    _learned = {...widget.learnedSigns};
    _rememberLesson();
  }

  /// Feeds "Continue from last lesson" on the Learning Path dashboard.
  void _rememberLesson() {
    final l = widget.language;
    if (l == null) return;
    LearningProgressService.instance
        .setLastLesson(pathLangFor(l), _current.label);
  }

  SignEntry get _current => widget.signs[_index];
  bool get _isLearned => _learned.contains(_current.label);
  bool get _hasPrev => _index > 0;
  bool get _hasNext => _index < widget.signs.length - 1;

  String get _tip {
    final code = _current.label.codeUnitAt(0);
    final tips = isUrdu ? _tipsUr : _tipsEn;
    return tips[code % tips.length];
  }

  void _go(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= widget.signs.length) return;
    setState(() => _index = next);
    _rememberLesson();
  }

  void _toggleLearned() {
    setState(() {
      if (_isLearned) {
        _learned.remove(_current.label);
      } else {
        _learned.add(_current.label);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _learned);
      },
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF7567F8), Color(0xFF5646D8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      children: [
                        const SizedBox(height: 12),
                        _buildSignRow(),
                        const SizedBox(height: 24),
                        _buildLabelPill(),
                        const SizedBox(height: 20),
                        LetterAidCard(
                          key: ValueKey('aid_${_current.label}'),
                          label: _current.label,
                          isPsl: widget.language == SignLanguage.psl,
                        ),
                        const SizedBox(height: 20),
                        _buildTipCard(),
                        const SizedBox(height: 28),
                        if (widget.language != null) ...[
                          _buildPracticeButton(),
                          const SizedBox(height: 14),
                        ],
                        _buildLearnedButton(),
                        const SizedBox(height: 40),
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

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white),
            onPressed: () => Navigator.pop(context, _learned),
          ),
          const Spacer(),
          Column(
            children: [
              Text(
                tr('Learn to Sign', 'اشارے سیکھیں'),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Poppins',
                ),
              ),
              Text(
                tr('${_index + 1} of ${widget.signs.length}',
                    '${_index + 1} / ${widget.signs.length}'),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 11,
                  fontFamily: 'Poppins',
                ),
              ),
            ],
          ),
          const Spacer(),
          const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _buildSignRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          _navArrow(Icons.chevron_left_rounded, _hasPrev, () => _go(-1)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: _buildSignImage(key: ValueKey(_current.label)),
              ),
            ),
          ),
          _navArrow(Icons.chevron_right_rounded, _hasNext, () => _go(1)),
        ],
      ),
    );
  }

  Widget _navArrow(IconData icon, bool enabled, VoidCallback onTap) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: enabled ? 1 : 0.3,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, color: Colors.white, size: 28),
        ),
      ),
    );
  }

  Widget _buildSignImage({Key? key}) {
    return Container(
      key: key,
      width: double.infinity,
      height: 300,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: _current.imagePath != null
          ? Image.asset(
              _current.imagePath!,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              isAntiAlias: true,
              errorBuilder: (_, __, ___) => const _FallbackHand(),
            )
          : const _FallbackHand(),
    );
  }

  Widget _buildLabelPill() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (child, anim) =>
          ScaleTransition(scale: anim, child: child),
      child: Container(
        key: ValueKey(_current.label),
        padding: const EdgeInsets.symmetric(horizontal: 44, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Text(
          _current.label,
          style: const TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w900,
            color: AppColors.primary,
            fontFamily: 'Poppins',
          ),
        ),
      ),
    );
  }

  Widget _buildTipCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2), width: 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.tips_and_updates_rounded,
                  color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Practice Tip', 'مشق کا مشورہ'),
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      fontFamily: 'Poppins',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _tip,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12,
                      fontFamily: 'Poppins',
                      height: 1.5,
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

  Widget _buildPracticeButton() {
    return GestureDetector(
      onTap: () async {
        final passed = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => PracticeScreen(
              language: widget.language!,
              target: _current.label,
              imagePath: _current.imagePath,
              hasNext: _hasNext,
            ),
          ),
        );
        if (passed == true && mounted) {
          setState(() => _learned.add(_current.label));
          if (_hasNext) _go(1);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_rounded, color: AppColors.primary, size: 22),
            const SizedBox(width: 10),
            Text(
              tr('Practice with camera', 'کیمرے سے مشق کریں'),
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
                fontFamily: 'Poppins',
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLearnedButton() {
    final learned = _isLearned;
    return GestureDetector(
      onTap: _toggleLearned,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 15),
        decoration: BoxDecoration(
          color: learned ? Colors.green.shade600 : Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: learned
                ? Colors.green.shade400
                : Colors.white.withValues(alpha: 0.45),
            width: 1.5,
          ),
          boxShadow: learned
              ? [
                  BoxShadow(
                      color: Colors.green.withValues(alpha: 0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 6))
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                learned
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: Colors.white,
                size: 22,
                key: ValueKey(learned),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              learned
                  ? tr('Learned!', 'سیکھ لیا!')
                  : tr('Mark as Learned', 'سیکھا ہوا نشان زد کریں'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontFamily: 'Poppins',
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FallbackHand extends StatelessWidget {
  const _FallbackHand();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.pan_tool_rounded, size: 80, color: Colors.white54),
        const SizedBox(height: 12),
        Text(
          tr('Image not available', 'تصویر دستیاب نہیں'),
          style: const TextStyle(color: Colors.white54, fontSize: 12, fontFamily: 'Poppins'),
        ),
      ],
    );
  }
}
