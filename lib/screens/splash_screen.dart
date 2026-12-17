import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'onboarding_screen.dart';
import '../theme/app_colors.dart';
import '../widgets/auth_wrapper.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _mainCtrl;
  late AnimationController _pulseCtrl;
  late AnimationController _particleCtrl;
  late AnimationController _textCtrl;

  late Animation<double> _logoScale;
  late Animation<double> _logoOpacity;
  late Animation<double> _pulse;
  late Animation<Offset> _taglineSlide;
  late Animation<double> _taglineOpacity;

  @override
  void initState() {
    super.initState();
    _mainCtrl = AnimationController(
        duration: const Duration(milliseconds: 900), vsync: this);
    _pulseCtrl = AnimationController(
        duration: const Duration(milliseconds: 1800), vsync: this)
      ..repeat(reverse: true);
    _particleCtrl =
        AnimationController(duration: const Duration(seconds: 8), vsync: this)
          ..repeat();
    _textCtrl = AnimationController(
        duration: const Duration(milliseconds: 650), vsync: this);

    _logoScale = CurvedAnimation(
        parent: _mainCtrl,
        curve: const Interval(0.0, 0.7, curve: Curves.elasticOut));
    _logoOpacity = CurvedAnimation(
        parent: _mainCtrl,
        curve: const Interval(0.0, 0.4, curve: Curves.easeIn));
    _pulse = Tween<double>(begin: 0.94, end: 1.06).animate(
        CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
    _taglineSlide =
        Tween<Offset>(begin: const Offset(0, 0.6), end: Offset.zero).animate(
            CurvedAnimation(parent: _textCtrl, curve: Curves.easeOutCubic));
    _taglineOpacity =
        CurvedAnimation(parent: _textCtrl, curve: Curves.easeIn);

    _mainCtrl.forward();
    Future.delayed(const Duration(milliseconds: 300),
        () { if (mounted) _textCtrl.forward(); });
    _handleAppStartup();
  }

  Future<void> _handleAppStartup() async {
    // Just long enough for the logo animation. The camera permission is asked
    // on the camera screen itself, so it no longer holds up app start.
    await Future.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    final bool isLoggedIn = FirebaseAuth.instance.currentUser != null;
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (_, a, __) =>
            isLoggedIn ? const AuthWrapper() : const OnboardingScreen(),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 350),
      ),
    );
  }

  @override
  void dispose() {
    _mainCtrl.dispose();
    _pulseCtrl.dispose();
    _particleCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      body: Stack(
        children: [
          // Deep navy-to-blue gradient
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF1B2140), Color(0xFF10172A), Color(0xFF141B2E)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),

          // Floating particles
          AnimatedBuilder(
            animation: _particleCtrl,
            builder: (_, __) => CustomPaint(
              painter: _ParticlesPainter(_particleCtrl.value),
              size: size,
            ),
          ),

          // Pulsing glow orb behind logo
          Center(
            child: ScaleTransition(
              scale: _pulse,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF7567F8).withValues(alpha: 0.35),
                      const Color(0xFF5646D8).withValues(alpha: 0.10),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // Horizontal accent lines
          Positioned(
            top: size.height * 0.15,
            left: 0,
            right: 0,
            child: FadeTransition(
              opacity: _logoOpacity,
              child: Row(
                children: [
                  const Spacer(flex: 1),
                  Container(
                    width: size.width * 0.25,
                    height: 1,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.transparent, const Color(0xFF75DCEB).withValues(alpha: 0.18)],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Container(
                    width: size.width * 0.25,
                    height: 1,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [const Color(0xFF75DCEB).withValues(alpha: 0.18), Colors.transparent],
                      ),
                    ),
                  ),
                  const Spacer(flex: 1),
                ],
              ),
            ),
          ),

          // Main centered content
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // App logo presented directly as a crisp icon (the logo already
                // has its own rounded tile + mark), with a soft blue glow.
                // No translucent wrapper box → no "box-in-box" look.
                FadeTransition(
                  opacity: _logoOpacity,
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: Container(
                      width: 168,
                      height: 168,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(40),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF75DCEB).withValues(alpha: 0.16),
                            blurRadius: 38,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(40),
                        child: Image.asset(
                          'assets/icons/with_sign.png',
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.sign_language_rounded,
                            size: 64,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 40),

                // App name with gradient text
                SlideTransition(
                  position: _taglineSlide,
                  child: FadeTransition(
                    opacity: _taglineOpacity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                      children: [
                        ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [Color(0xFFF4F5FF), Color(0xFFB9AEFF)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ).createShader(bounds),
                          child: const Text(
                            'ISHARA',
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 44,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 14,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                                color: const Color(0xFF75DCEB).withValues(alpha: 0.25)),
                            color: const Color(0xFF75DCEB).withValues(alpha: 0.06),
                          ),
                          child: Text(
                            'EVERY GESTURE HAS A VOICE',
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFFB9AEFF),
                              letterSpacing: 2.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Bottom loading area
          Positioned(
            bottom: 56,
            left: 0,
            right: 0,
            child: FadeTransition(
              opacity: _taglineOpacity,
              child: Column(
                children: [
                  const _PulsingDots(),
                  const SizedBox(height: 16),
                  Text(
                    'Initializing AI Engine...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 11,
                      color: const Color(0xFFBFC6E0),
                      letterSpacing: 0.5,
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
}

// Floating particle painter

class _ParticlesPainter extends CustomPainter {
  final double progress;
  _ParticlesPainter(this.progress);

  static final _rng = Random(77);
  static final _particles = List.generate(30, (i) => _Particle(
    x: _rng.nextDouble(),
    y: _rng.nextDouble(),
    size: _rng.nextDouble() * 0.5 + 0.08,
    speed: _rng.nextDouble() * 0.06 + 0.01,
    phase: _rng.nextDouble(),
  ));

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in _particles) {
      final animY = (p.y - progress * p.speed * 5) % 1.0;
      final y = animY < 0 ? animY + 1.0 : animY;
      final opacity = (sin((progress + p.phase) * pi * 2) * 0.5 + 0.5) * 0.18 + 0.04;
      canvas.drawCircle(
        Offset(p.x * size.width, y * size.height),
        p.size * 3.5,
        Paint()
          ..color = const Color(0xFF75DCEB).withValues(alpha: opacity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }
  }

  @override
  bool shouldRepaint(_ParticlesPainter old) => old.progress != progress;
}

class _Particle {
  final double x, y, size, speed, phase;
  const _Particle({required this.x, required this.y, required this.size,
      required this.speed, required this.phase});
}

// Three pulsing dots loading indicator

class _PulsingDots extends StatefulWidget {
  const _PulsingDots();
  @override
  State<_PulsingDots> createState() => _PulsingDotsState();
}

class _PulsingDotsState extends State<_PulsingDots>
    with TickerProviderStateMixin {
  final List<AnimationController> _ctrls = [];

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 3; i++) {
      final c = AnimationController(
          duration: const Duration(milliseconds: 600), vsync: this);
      Future.delayed(Duration(milliseconds: i * 180), () {
        if (mounted) c.repeat(reverse: true);
      });
      _ctrls.add(c);
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls) { c.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        3,
        (i) => AnimatedBuilder(
          animation: _ctrls[i],
          builder: (_, __) {
            final v = _ctrls[i].value;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: 7 + v * 3,
              height: 7 + v * 3,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF75DCEB).withValues(alpha: 0.35 + v * 0.45),
                boxShadow: v > 0.5
                    ? [
                        BoxShadow(
                          color: AppColors.secondary.withValues(alpha: v * 0.5),
                          blurRadius: 8,
                          spreadRadius: 1,
                        )
                      ]
                    : null,
              ),
            );
          },
        ),
      ),
    );
  }
}
