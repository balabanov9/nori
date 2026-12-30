import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Soft, battery-friendly Ice Cyan snowfall rendered strictly during December.
/// Automatically pauses when the app goes to background and never intercepts touches.
class SnowfallOverlay extends StatefulWidget {
  const SnowfallOverlay({
    super.key,
    this.animate = true,
    this.boost = false,
  });

  final bool animate;
  final bool boost;

  @override
  State<SnowfallOverlay> createState() => _SnowfallOverlayState();
}

class _SnowfallOverlayState extends State<SnowfallOverlay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 26),
  );
  late final List<_Flake> _flakes = _generateFlakes(28);

  static List<_Flake> _generateFlakes(int count) {
    final rng = math.Random(202612);
    return List.generate(count, (i) {
      final depth = rng.nextDouble(); // 0 = far/small, 1 = near/larger
      return _Flake(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        radius: 1.3 + depth * 2.4,
        speed: 0.45 + depth * 0.95,
        swayAmp: 0.010 + rng.nextDouble() * 0.022,
        swayFreq: 1.0 + rng.nextInt(3).toDouble(),
        phase: rng.nextDouble() * math.pi * 2,
        alpha: 0.16 + depth * 0.34,
        tinted: i % 3 != 0,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.animate) {
      _ctrl.repeat();
    } else {
      _ctrl.value = 0.25;
    }
  }

  @override
  void didUpdateWidget(covariant SnowfallOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) {
      if (widget.animate) {
        _ctrl.repeat();
      } else {
        _ctrl.stop();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.animate) return;
    if (state == AppLifecycleState.resumed) {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    } else {
      if (_ctrl.isAnimating) _ctrl.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) => CustomPaint(
              painter: _SnowPainter(
                flakes: _flakes,
                progress: _ctrl.value,
                boost: widget.boost,
              ),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

class _Flake {
  const _Flake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.swayAmp,
    required this.swayFreq,
    required this.phase,
    required this.alpha,
    required this.tinted,
  });

  final double x;
  final double y;
  final double radius;
  final double speed;
  final double swayAmp;
  final double swayFreq;
  final double phase;
  final double alpha;
  final bool tinted;
}

class _SnowPainter extends CustomPainter {
  const _SnowPainter({
    required this.flakes,
    required this.progress,
    required this.boost,
  });

  final List<_Flake> flakes;
  final double progress;
  final bool boost;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..style = PaintingStyle.fill;
    final glowPaint = Paint()
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);

    final boostMul = boost ? 1.18 : 1.0;

    for (final f in flakes) {
      final ny = (f.y + progress * f.speed) % 1.0;
      final sway = math.sin(progress * math.pi * 2 * f.swayFreq + f.phase) * f.swayAmp;
      final nx = (f.x + sway) % 1.0;

      final dx = nx * size.width;
      final dy = ny * size.height;
      // Gently fade flakes near the very top/bottom edges
      final edgeFade = (ny < 0.06)
          ? (ny / 0.06)
          : (ny > 0.88 ? ((1.0 - ny) / 0.12) : 1.0);
      final alpha = (f.alpha * boostMul * edgeFade).clamp(0.0, 0.72);
      final baseColor = f.tinted ? const Color(0xFF7DD3FC) : const Color(0xFFDCF2FF);

      if (f.radius >= 2.6) {
        glowPaint.color = baseColor.withValues(alpha: alpha * 0.45);
        canvas.drawCircle(Offset(dx, dy), f.radius * 1.9, glowPaint);
      }
      paint.color = baseColor.withValues(alpha: alpha);
      canvas.drawCircle(Offset(dx, dy), f.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.boost != boost;
}
