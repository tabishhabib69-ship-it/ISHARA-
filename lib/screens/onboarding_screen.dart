import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../widgets/auth_wrapper.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  late AnimationController _animCtrl;

  final List<_OnboardingData> _pages = const [
    _OnboardingData(
      title: "Real-time AI Translation",
      description:
          "Convert sign language gestures into clear text and speech instantly using our advanced AI engine.",
      icon: Icons.camera_enhance_rounded,
      color: Color(0xFF7567F8),
    ),
    _OnboardingData(
      title: "Learn Sign Language",
      description:
          "Access a rich library of signs and practice your skills with interactive modules designed for all levels.",
      icon: Icons.school_rounded,
      color: Color(0xFF75DCEB),
    ),
    _OnboardingData(
      title: "Seamless Communication",
      description:
          "Break communication barriers and connect with the world around you like never before.",
      icon: Icons.forum_rounded,
      color: Color(0xFF2F8FA0),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animCtrl =
        AnimationController(duration: const Duration(milliseconds: 300), vsync: this);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _animCtrl.dispose();
    super.dispose();
  }

  void _navigateToApp() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const AuthWrapper()),
    );
  }

  void _nextPage() {
    if (_currentPage == _pages.length - 1) {
      _navigateToApp();
    } else {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeOutQuint,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isLast = _currentPage == _pages.length - 1;
    return Scaffold(
      backgroundColor: const Color(0xFF10172A),
      body: Stack(
        children: [
          // Page content
          PageView.builder(
            controller: _pageController,
            itemCount: _pages.length,
            onPageChanged: (index) => setState(() => _currentPage = index),
            itemBuilder: (_, index) => _buildPage(_pages[index], size),
          ),

          // Bottom navigation row: [SKIP] [•••] [NEXT]
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
              decoration: BoxDecoration(
                color: const Color(0xFF141B2E),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // SKIP (hidden on last page)
                  SizedBox(
                    width: 72,
                    child: isLast
                        ? null
                        : TextButton(
                            onPressed: _navigateToApp,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                            ),
                            child: const Text(
                              'SKIP',
                              style: TextStyle(
                                color: Color(0xFF8E96B3),
                                fontWeight: FontWeight.w700,
                                fontFamily: 'Poppins',
                                fontSize: 13,
                              ),
                            ),
                          ),
                  ),

                  // Page indicators — centered
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _pages.length,
                        (i) => _buildIndicator(i == _currentPage,
                            _pages[_currentPage].color),
                      ),
                    ),
                  ),

                  // NEXT / GET STARTED
                  SizedBox(
                    width: 72,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        onTap: _nextPage,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 13),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                _pages[_currentPage].color,
                                _pages[_currentPage].color.withValues(alpha: 0.8),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: _pages[_currentPage].color
                                    .withValues(alpha: 0.35),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Icon(
                            isLast
                                ? Icons.check_rounded
                                : Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIndicator(bool isActive, Color color) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      margin: const EdgeInsets.symmetric(horizontal: 5),
      height: 8,
      width: isActive ? 28 : 8,
      decoration: BoxDecoration(
        color: isActive ? color : Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }

  Widget _buildPage(_OnboardingData data, Size size) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(32, 60, 32, 120),
      child: ConstrainedBox(
      constraints: BoxConstraints(
          minHeight: (box.maxHeight - 180).clamp(0.0, double.infinity)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Icon container with gradient ring
          Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  data.color.withValues(alpha: 0.08),
                  data.color.withValues(alpha: 0.03),
                  Colors.transparent,
                ],
              ),
            ),
            child: Center(
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: data.color.withValues(alpha: 0.1),
                  border: Border.all(
                    color: data.color.withValues(alpha: 0.2),
                    width: 2,
                  ),
                ),
                child: Icon(data.icon, size: 56, color: data.color),
              ),
            ),
          ),

          const SizedBox(height: 52),

          // Title
          Text(
            data.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: Color(0xFFF4F5FF),
              height: 1.2,
            ),
          ),

          const SizedBox(height: 16),

          // Description
          Text(
            data.description,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 15,
              color: const Color(0xFFBFC6E0),
              height: 1.65,
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }
}

class _OnboardingData {
  final String title;
  final String description;
  final IconData icon;
  final Color color;

  const _OnboardingData({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
  });
}
