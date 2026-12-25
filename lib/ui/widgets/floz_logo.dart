import 'package:flutter/material.dart';

import '../../theme/floz_theme.dart';

/// Minimalist vector Nori brand mark: folded origami "N" wave ribbon in Ice Cyan / Cobalt.
class FlozLogoMark extends StatelessWidget {
  const FlozLogoMark({super.key, this.size = 28, this.withGlow = false});

  final double size;
  final bool withGlow;

  @override
  Widget build(BuildContext context) {
    Widget mark = SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _NoriRibbonPainter()),
    );
    if (withGlow) {
      mark = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: FlozColors.mint.withValues(alpha: 0.34),
              blurRadius: size * 0.72,
              spreadRadius: size * 0.04,
            ),
          ],
        ),
        child: mark,
      );
    }
    return mark;
  }
}

class _NoriRibbonPainter extends CustomPainter {
  const _NoriRibbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final strokeW = w * 0.20;
    final paintLeft = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
      ).createShader(Offset.zero & size)
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final paintRight = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [Color(0xFF0369A1), Color(0xFF7DD3FC)],
      ).createShader(Offset.zero & size)
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final paintDiag = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFE0F2FE), Color(0xFF38BDF8), Color(0xFF0284C7)],
      ).createShader(Offset.zero & size)
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final leftX = w * 0.24;
    final rightX = w * 0.76;
    final topY = h * 0.22;
    final botY = h * 0.78;

    // Left vertical pillar
    canvas.drawLine(Offset(leftX, botY), Offset(leftX, topY), paintLeft);
    // Right vertical pillar
    canvas.drawLine(Offset(rightX, botY), Offset(rightX, topY), paintRight);
    // Diagonal connecting wave-ribbon (on top for crisp depth)
    canvas.drawLine(Offset(leftX, topY), Offset(rightX, botY), paintDiag);
  }

  @override
  bool shouldRepaint(covariant _NoriRibbonPainter oldDelegate) => false;
}

class FlozWordmark extends StatelessWidget {
  const FlozWordmark({super.key, this.fontSize = 20});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FlozLogoMark(size: fontSize * 1.18),
        const SizedBox(width: 8),
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [FlozColors.ink, FlozColors.mintSoft],
          ).createShader(bounds),
          child: Text(
            'Nori',
            style: TextStyle(
              fontSize: fontSize + 1,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
        ),
      ],
    );
  }
}
