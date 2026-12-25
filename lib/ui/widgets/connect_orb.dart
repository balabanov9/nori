import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/floz_models.dart';
import '../../theme/floz_theme.dart';

/// 120 FPS performance-tuned Apple iOS 26 Liquid Glass Connect orb:
/// - spring press-scale bounce
/// - dual counter-rotating luminous sweep rings while connecting
/// - gentle breathing pulse + expanding sonar ripple waves when connected
/// - layered optical glass dome (zero per-frame BackdropFilter or dynamic blur shadow)
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.status,
    required this.onTap,
  });

  final TunnelStatus status;
  final VoidCallback onTap;

  @override
  State<ConnectOrb> createState() => _ConnectOrbState();
}

class _ConnectOrbState extends State<ConnectOrb> with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  bool _down = false;

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant ConnectOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) _syncControllers();
  }

  void _syncControllers() {
    if (widget.status == TunnelStatus.connecting) {
      if (!_spin.isAnimating) _spin.repeat();
      _pulse.stop();
      _pulse.value = 0;
    } else if (widget.status == TunnelStatus.connected) {
      _spin.stop();
      _spin.reset();
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _spin.stop();
      _spin.reset();
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isOn = widget.status == TunnelStatus.connected;
    final isBusy = widget.status == TunnelStatus.connecting;

    // Static inner center lens cached outside the animation builder
    final staticCenter = AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isOn
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF52F9B7),
                  FlozColors.mint,
                  Color(0xFF0284C7),
                ],
              )
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF283530), Color(0xFF131A17)],
              ),
        border: Border.all(
          color: isOn ? const Color(0xCCFFFFFF) : const Color(0x38FFFFFF),
          width: 1.2,
        ),
        boxShadow: isOn
            ? const [
                BoxShadow(
                  color: Color(0x6638BDF8),
                  blurRadius: 20,
                  offset: Offset(0, 5),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x4D000000),
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 4,
            left: 12,
            right: 12,
            height: 52,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(60),
                    bottom: Radius.elliptical(60, 26),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: isOn ? 0.28 : 0.11),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) => ScaleTransition(
              scale: CurvedAnimation(
                parent: anim,
                curve: Curves.easeOutBack,
              ),
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: Icon(
              isOn
                  ? Icons.shield_rounded
                  : isBusy
                      ? Icons.bolt_rounded
                      : Icons.power_settings_new_rounded,
              key: ValueKey(widget.status),
              size: 46,
              color: isOn
                  ? const Color(0xFF051810)
                  : isBusy
                      ? FlozColors.mintSoft
                      : FlozColors.ink,
            ),
          ),
        ],
      ),
    );

    final staticOuterDome = Container(
      width: 186,
      height: 186,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.28, -0.34),
          radius: 1.05,
          colors: isOn
              ? const [Color(0x4A7DD3FC), Color(0x2838BDF8), Color(0x16081B30)]
              : const [Color(0x2AFFFFFF), Color(0x14162235), Color(0x0E091220)],
          stops: const [0.0, 0.55, 1.0],
        ),
        border: Border.all(
          color: isOn
              ? FlozColors.mintSoft.withValues(alpha: 0.52)
              : isBusy
                  ? FlozColors.mint.withValues(alpha: 0.36)
                  : const Color(0x3AFFFFFF),
          width: 1.25,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 6,
            left: 16,
            right: 16,
            height: 82,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(100),
                    bottom: Radius.elliptical(100, 44),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: isOn ? 0.17 : 0.10),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: 152,
            height: 152,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isOn
                    ? FlozColors.mintSoft.withValues(alpha: 0.28)
                    : const Color(0x1AFFFFFF),
                width: 0.9,
              ),
            ),
          ),
          staticCenter,
        ],
      ),
    );

    return RepaintBoundary(
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.93 : 1.0,
          duration: Duration(milliseconds: _down ? 95 : 220),
          curve: _down ? Curves.easeOutCubic : Curves.easeOutBack,
          child: SizedBox(
            width: 224,
            height: 224,
            child: AnimatedBuilder(
              animation: Listenable.merge([_spin, _pulse]),
              child: staticOuterDome,
              builder: (_, orbChild) {
                final p1 = _pulse.value;
                final p2 = (_pulse.value + 0.5) % 1.0;
                final breath = isOn ? 1.0 + math.sin(p1 * math.pi * 2) * 0.022 : 1.0;

                return Stack(
                  alignment: Alignment.center,
                  children: [
                    // Cheap radial halo replaces expensive per-frame 56px Gaussian shadow
                    if (isOn)
                      IgnorePointer(
                        child: Container(
                          width: 224,
                          height: 224,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                Color(0x4038BDF8),
                                Color(0x1438BDF8),
                                Colors.transparent,
                              ],
                              stops: [0.42, 0.72, 1.0],
                            ),
                          ),
                        ),
                      ),
                    if (isOn)
                      CustomPaint(
                        size: const Size.square(224),
                        painter: _SonarRingsPainter(p1: p1, p2: p2),
                      ),
                    Transform.scale(
                      scale: breath,
                      child: orbChild,
                    ),
                    if (isBusy) ...[
                      Transform.rotate(
                        angle: _spin.value * math.pi * 2,
                        child: const CustomPaint(
                          size: Size.square(166),
                          painter: _SweepArcPainter(
                            color: FlozColors.mint,
                            strokeWidth: 3.0,
                            sweep: math.pi * 0.85,
                          ),
                        ),
                      ),
                      Transform.rotate(
                        angle: -_spin.value * math.pi * 2 * 1.4,
                        child: CustomPaint(
                          size: const Size.square(144),
                          painter: _SweepArcPainter(
                            color: FlozColors.mintSoft.withValues(alpha: 0.72),
                            strokeWidth: 2.2,
                            sweep: math.pi * 0.55,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws both expanding sonar rings in ONE lightweight canvas pass —
/// zero `Opacity` offscreen `saveLayer` allocations per frame!
class _SonarRingsPainter extends CustomPainter {
  const _SonarRingsPainter({required this.p1, required this.p2});

  final double p1;
  final double p2;

  void _drawRing(Canvas canvas, Offset center, double progress) {
    final radius = 90.0 + progress * 22.0;
    final alpha = (1.0 - progress).clamp(0.0, 1.0) * 0.36;
    if (alpha <= 0.01) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = FlozColors.mint.withValues(alpha: alpha);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    _drawRing(canvas, center, p1);
    _drawRing(canvas, center, p2);
  }

  @override
  bool shouldRepaint(covariant _SonarRingsPainter old) =>
      old.p1 != p1 || old.p2 != p2;
}

class _SweepArcPainter extends CustomPainter {
  const _SweepArcPainter({
    required this.color,
    required this.strokeWidth,
    required this.sweep,
  });

  final Color color;
  final double strokeWidth;
  final double sweep;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [
          color.withValues(alpha: 0.0),
          color.withValues(alpha: 0.35),
          color,
        ],
        stops: const [0.0, 0.55, 1.0],
        endAngle: sweep,
      ).createShader(rect);
    canvas.drawArc(rect.deflate(strokeWidth), 0, sweep, false, paint);
  }

  @override
  bool shouldRepaint(covariant _SweepArcPainter old) =>
      old.color != color || old.sweep != sweep;
}
