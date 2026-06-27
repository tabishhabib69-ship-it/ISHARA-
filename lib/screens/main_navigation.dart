import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'translation_history_screen.dart';
import 'camera_translate_screen.dart';
import 'learning.dart';
import '../theme/app_colors.dart';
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
      body: _screens[_currentIndex.clamp(0, _screens.length - 1)],
      bottomNavigationBar: _buildBottomNav(isDark),
    );
  }

  Widget _buildBottomNav(bool isDark) {
    final bg = isDark ? const Color(0xFF1E293B) : Colors.white;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
            blurRadius: 18,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left group
              _tab(0, Icons.home_rounded, Icons.home_outlined, 'Home', isDark),
              _tab(3, Icons.menu_book_rounded, Icons.menu_book_outlined, 'Learn', isDark),
              // Center raised camera button
              _centerCameraButton(isDark),
              // Right group
              _tab(2, Icons.history_rounded, Icons.history_outlined, 'History', isDark),
              _tab(4, Icons.person_rounded, Icons.person_outline_rounded, 'Profile', isDark),
            ],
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              border: Border.all(color: bgColor(isDark), width: 4),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: isActive ? 0.45 : 0.3),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 26),
          ),
        ),
      ),
    );
  }

  Color bgColor(bool isDark) => isDark ? const Color(0xFF1E293B) : Colors.white;

  Widget _tab(int index, IconData activeIcon, IconData inactiveIcon, String label, bool isDark) {
    final isActive = _currentIndex == index;
    const activeColor = AppColors.primary;
    final inactiveColor = isDark ? Colors.white38 : Colors.grey.shade400;

    return Expanded(
      child: GestureDetector(
        onTap: () => switchTab(index),
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isActive ? activeIcon : inactiveIcon,
              color: isActive ? activeColor : inactiveColor,
              size: 24,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontFamily: 'Poppins',
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
                color: isActive ? activeColor : inactiveColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
