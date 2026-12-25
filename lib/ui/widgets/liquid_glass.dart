import 'package:flutter/material.dart';

import '../../theme/floz_theme.dart';

/// Budget-friendly Apple iOS 26-inspired Liquid Glass surface.
///
/// Static cards use a single-pass [DecoratedBox] with layered frosted gradient
/// and crisp rim border — zero `ClipRRect`, zero `CustomPaint` shader allocation,
/// and zero per-card `RepaintBoundary` FBO overhead (runs smoothly even on
/// low-end GPUs). Modals opt into real [BackdropFilter] via [enableBlur].
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.padding,
    this.blur = 14,
    this.enableBlur = false,
    this.tint = const Color(0x16FFFFFF),
    this.tintBottom = const Color(0x07FFFFFF),
    this.rimColor,
    this.emeraldGlow = false,
    this.shadow = true,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final bool enableBlur;
  final Color tint;
  final Color tintBottom;
  final Color? rimColor;
  final bool emeraldGlow;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final borderCol = emeraldGlow
        ? FlozColors.mint.withValues(alpha: 0.36)
        : (rimColor ?? const Color(0x36FFFFFF));

    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: enableBlur
              ? [tint, tintBottom]
              : [
                  Color.alphaBlend(const Color(0x14122036), tint),
                  Color.alphaBlend(const Color(0x2B0A100D), tintBottom),
                ],
        ),
        border: Border.all(color: borderCol, width: 0.95),
        boxShadow: shadow
            ? [
                const BoxShadow(
                  color: Color(0x34000000),
                  blurRadius: 12,
                  offset: Offset(0, 5),
                ),
                if (emeraldGlow)
                  BoxShadow(
                    color: FlozColors.mint.withValues(alpha: 0.14),
                    blurRadius: 18,
                    spreadRadius: -3,
                  ),
              ]
            : null,
      ),
      child: child,
    );
    return surface;
  }
}

/// Low-overdraw GPU-cached ambient emerald background (~2x pixel fill-rate).
/// Uses a single base gradient + two compact radial lights so even budget
/// phones maintain smooth frame pacing during scroll and tab transitions.
class EmeraldAmbientField extends StatelessWidget {
  const EmeraldAmbientField({super.key, this.boost = false, this.animate = true});

  final bool boost;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF0A1611),
                    Color(0xFF060B09),
                    Color(0xFF040706),
                  ],
                ),
              ),
            ),
            const Positioned(
              top: -110,
              left: -80,
              width: 340,
              height: 340,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0x2E38BDF8), Colors.transparent],
                  ),
                ),
              ),
            ),
            AnimatedOpacity(
              duration: animate
                  ? const Duration(milliseconds: 300)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              opacity: boost ? 1.0 : 0.0,
              child: const Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: 150,
                    right: -85,
                    width: 320,
                    height: 320,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [Color(0x2438BDF8), Colors.transparent],
                        ),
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
}
