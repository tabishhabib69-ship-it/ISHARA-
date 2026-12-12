import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'translation_history_screen.dart';
import 'camera_translate_screen.dart';
import 'learning.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';
import '../services/voice_guide_service.dart';
import '../services/incoming_share_service.dart';
import 'incoming_message_screen.dart';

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
    // A message shared in from WhatsApp opens the Incoming Message screen.
    IncomingShareService.instance.addListener(_openSharedMessage);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openSharedMessage());
  }

  void _openSharedMessage() {
    if (!mounted) return;
    final text = IncomingShareService.instance.consume();
    if (text == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => IncomingMessageScreen(initialText: text),
    ));
  }

  @override
  void dispose() {
    IncomingShareService.instance.removeListener(_openSharedMessage);
    super.dispose();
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

  /// Floating dark pill nav; the selected tab is a white pill.
  Widget _buildBottomNav(bool isDark) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            color: const Color(0xFF141B2E),
            border: Border.all(color: const Color(0xFFF4F5FF).withValues(alpha: 0.12)),
            boxShadow: [
              BoxShadow(
                color: AppColors.button.withValues(alpha: 0.30),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              _tab(0, Icons.home_rounded, Icons.home_outlined, 'Home', isDark),
              _tab(3, Icons.menu_book_rounded, Icons.menu_book_outlined,
                  'Learn', isDark),
              _centerCameraButton(isDark),
              _tab(2, Icons.history_rounded, Icons.history_outlined, 'History',
                  isDark),
              _tab(4, Icons.person_rounded, Icons.person_outline_rounded,
                  'Profile', isDark),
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
          child: AnimatedScale(
            scale: isActive ? 1.06 : 1,
            duration: const Duration(milliseconds: 200),
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: AppColors.button,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.40),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(Icons.camera_alt_rounded,
                  color: Colors.white,
                  size: 25),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(int index, IconData activeIcon, IconData inactiveIcon,
      String label, bool isDark) {
    final isActive = _currentIndex == index;
    const activeColor = Colors.white;
    const inactiveColor = Color(0xFF8E96B3);

    return Expanded(
      child: GestureDetector(
        onTap: () => switchTab(index),
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: isActive ? AppColors.button : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isActive ? activeIcon : inactiveIcon,
                    color: isActive ? activeColor : inactiveColor, size: 23),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.2,
                      fontFamily: 'Poppins',
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      color: isActive ? activeColor : inactiveColor,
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
}
