import 'dart:ui';

import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'translation_history_screen.dart';
import 'camera_translate_screen.dart';
import 'learning.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';
import '../services/voice_guide_service.dart';

class MainNavigation extends StatefulWidget {
  final int initialIndex;
  const MainNavigation({super.key, this.initialIndex = 0});

  @override
  MainNavigationState createState() => MainNavigationState();
}

class MainNavigationState extends State<MainNavigation> {
  late int _currentIndex;

  // Order: Home(0), Camera(1), History(2), Learn(3), Profile(4)
  final List<Widget> _screens = [
    const HomeScreen(),
    const CameraTranslateScreen(),
    const TranslationHistoryScreen(),
    const SignLanguagePage(),
    const ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    // Voice Guidance: announce the starting screen for blind users.
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => VoiceGuideService.instance.announceTab(_currentIndex));
  }

  void switchTab(int index) {
    if (index != _currentIndex) VoiceGuideService.instance.announceTab(index);
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      extendBody: true,
      backgroundColor: isDark ? AppColors.backgroundDark : AppColors.background,
      body: WarmBackdrop(
        child: _screens[_currentIndex.clamp(0, _screens.length - 1)],
      ),
      bottomNavigationBar: _buildBottomNav(isDark),
    );
  }

  /// Floating frosted-glass pill.
  Widget _buildBottomNav(bool isDark) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: (isDark ? Colors.black : const Color(0xFFA8CFCF))
                    .withValues(alpha: isDark ? 0.45 : 0.35),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                height: 68,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  color: (isDark ? const Color(0xFF1C2629) : Colors.white)
                      .withValues(alpha: isDark ? 0.62 : 0.62),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: isDark ? 0.10 : 0.85),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    _tab(0, Icons.home_rounded, Icons.home_outlined, 'Home',
                        isDark),
                    _tab(3, Icons.menu_book_rounded, Icons.menu_book_outlined,
                        'Learn', isDark),
                    _centerCameraButton(isDark),
                    _tab(2, Icons.history_rounded, Icons.history_outlined,
                        'History', isDark),
                    _tab(4, Icons.person_rounded, Icons.person_outline_rounded,
                        'Profile', isDark),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _centerCameraButton(bool isDark) {
    final isActive = _currentIndex == 1;
    return Expanded(
      child: GestureDetector(
        onTap: () => switchTab(1),
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: AnimatedScale(
            scale: isActive ? 1.06 : 1,
            duration: const Duration(milliseconds: 200),
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                gradient: AppColors.heroGradient,
                shape: BoxShape.circle,
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.9), width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.40),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.camera_alt_rounded,
                  color: Colors.white, size: 25),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(int index, IconData activeIcon, IconData inactiveIcon,
      String label, bool isDark) {
    final isActive = _currentIndex == index;
    const activeColor = AppColors.primary;
    final inactiveColor = isDark ? Colors.white54 : AppColors.textLight;

    return Expanded(
      child: GestureDetector(
        onTap: () => switchTab(index),
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isActive
                  ? AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.13)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isActive ? activeIcon : inactiveIcon,
                    color: isActive ? activeColor : inactiveColor, size: 23),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    fontFamily: 'Poppins',
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: isActive ? activeColor : inactiveColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
