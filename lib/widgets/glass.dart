import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Translucent "glass" fill for cards sitting on the [WarmBackdrop].
Color glassFill(bool isDark) => isDark
    ? const Color(0xFF24313A).withValues(alpha: 0.62)
    : Colors.white.withValues(alpha: 0.66);

/// Bright rim that sells the glass edge.
Color glassRim(bool isDark) =>
    Colors.white.withValues(alpha: isDark ? 0.10 : 0.85);

/// Frosted-glass panel: blurred backdrop, translucent fill, bright rim.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blur;
  final Color? tint;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.blur = 16,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = tint ?? (isDark ? Colors.white : Colors.white);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                base.withValues(alpha: isDark ? 0.10 : 0.55),
                base.withValues(alpha: isDark ? 0.04 : 0.28),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: isDark ? 0.14 : 0.7),
              width: 1.2,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Skeuomorphic "soft clay" surface: raised with a light top-left highlight
/// and a warm bottom-right shadow. Press it and it sinks in.
class SoftButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Gradient? gradient;
  final Color? color;

  const SoftButton({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 20,
    this.padding = const EdgeInsets.all(16),
    this.gradient,
    this.color,
  });

  @override
  State<SoftButton> createState() => _SoftButtonState();
}

class _SoftButtonState extends State<SoftButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill =
        widget.color ?? (isDark ? AppColors.surfaceDark : AppColors.surface);
    final light = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.white.withValues(alpha: 0.95);
    final dark = isDark
        ? Colors.black.withValues(alpha: 0.55)
        : const Color(0xFFA9C4C8).withValues(alpha: 0.45);

    return GestureDetector(
      onTapDown:
          widget.onTap == null ? null : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 110),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: widget.gradient == null ? fill : null,
            gradient: widget.gradient,
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(
              color: Colors.white.withValues(alpha: isDark ? 0.06 : 0.6),
            ),
            boxShadow: _down
                ? [
                    BoxShadow(
                        color: dark.withValues(alpha: 0.25),
                        offset: const Offset(1, 1),
                        blurRadius: 3),
                  ]
                : [
                    BoxShadow(
                        color: dark,
                        offset: const Offset(6, 6),
                        blurRadius: 14),
                    BoxShadow(
                        color: light,
                        offset: const Offset(-5, -5),
                        blurRadius: 12),
                  ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Soft warm background with two blurred colour blobs, so glass panels on
/// top of it have something to frost.
class WarmBackdrop extends StatelessWidget {
  final Widget child;
  const WarmBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final k = isDark ? 0.55 : 1.0;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? const [Color(0xFF172023), Color(0xFF11181A)]
                    : const [Color(0xFFEEF8F8), Color(0xFFF4FAFB)],
              ),
            ),
          ),
        ),
        // Peach glow, top right.
        Positioned(
          top: -90,
          right: -70,
          child:
              _blob(const Color(0xFF8ED9E0).withValues(alpha: 0.55 * k), 280),
        ),
        // Mint glow, middle left.
        Positioned(
          top: 280,
          left: -110,
          child:
              _blob(const Color(0xFF9FE3D2).withValues(alpha: 0.55 * k), 300),
        ),
        // Honey glow, bottom right.
        Positioned(
          bottom: -60,
          right: -80,
          child:
              _blob(const Color(0xFFB8E2F2).withValues(alpha: 0.50 * k), 260),
        ),
        Positioned.fill(child: child),
      ],
    );
  }

  Widget _blob(Color c, double size) => IgnorePointer(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
        ),
      );
}
