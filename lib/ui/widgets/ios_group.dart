import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/floz_models.dart';
import '../../theme/floz_theme.dart';
import 'liquid_glass.dart';

/// Authentic Apple iOS 26 Liquid Glass grouped inset card container.
class IosGroup extends StatelessWidget {
  const IosGroup({super.key, this.header, this.footer, required this.children});

  final String? header;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              header!.toUpperCase(),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: FlozColors.secondary,
              ),
            ),
          ),
        LiquidGlass(
          borderRadius: 22,
          tint: const Color(0x1E152236),
          tintBottom: const Color(0x12121A17),
          rimColor: const Color(0x36FFFFFF),
          shadow: false,
          child: Column(children: children),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              footer!,
              style: const TextStyle(
                fontSize: 12,
                color: FlozColors.tertiary,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }
}

/// Apple Settings glossy tinted squircle icon badge (31x31, radius 9).
class SquircleIcon extends StatelessWidget {
  const SquircleIcon({
    super.key,
    required this.icon,
    required this.color,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 31,
      height: 31,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, Colors.white, 0.14)!,
            color,
          ],
        ),
        border: Border.all(color: const Color(0x28FFFFFF), width: 0.7),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 17.5, color: iconColor),
    );
  }
}

/// Crisp custom-painted country flag badge inside a Liquid Glass squircle.
/// Never produces tofu boxes on Linux/Windows/Web or Android!
class CountrySquircle extends StatelessWidget {
  const CountrySquircle({super.key, required this.code, this.size = 40});

  final String code;
  final double size;

  static const _supported = {
    'FI', 'NL', 'DE', 'SE', 'RU', 'JP', 'FR', 'PL', 'EE', 'KZ',
    'TR', 'GB', 'US', 'LV', 'LT', 'IT', 'ES', 'CH', 'NO', 'AT',
    'UA', 'SG', 'CA', 'EU',
  };

  @override
  Widget build(BuildContext context) {
    final upper = code.toUpperCase();
    if (!_supported.contains(upper)) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x28FFFFFF), Color(0x0EFFFFFF)],
          ),
          borderRadius: BorderRadius.circular(size * 0.29),
          border: Border.all(color: const Color(0x2EFFFFFF), width: 0.8),
        ),
        alignment: Alignment.center,
        child: Text(
          upper,
          style: TextStyle(
            fontSize: size * 0.33,
            fontWeight: FontWeight.w700,
            color: FlozColors.mintSoft,
            letterSpacing: 0.4,
          ),
        ),
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _FlagSquirclePainter(upper)),
    );
  }
}

class _FlagSquirclePainter extends CustomPainter {
  const _FlagSquirclePainter(this.code);

  final String code;

  void _hStripes(Canvas c, double w, double h, List<Color> colors) {
    final sh = h / colors.length;
    for (var i = 0; i < colors.length; i++) {
      c.drawRect(Rect.fromLTWH(0, i * sh, w, sh + 0.5), Paint()..color = colors[i]);
    }
  }

  void _vStripes(Canvas c, double w, double h, List<Color> colors) {
    final sw = w / colors.length;
    for (var i = 0; i < colors.length; i++) {
      c.drawRect(Rect.fromLTWH(i * sw, 0, sw + 0.5, h), Paint()..color = colors[i]);
    }
  }

  void _nordicCross(Canvas c, double w, double h, Color bg, Color cross, [Color? inner]) {
    c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = bg);
    final p = Paint()..color = cross;
    c.drawRect(Rect.fromLTWH(w * 0.29, 0, w * 0.19, h), p);
    c.drawRect(Rect.fromLTWH(0, h * 0.405, w, h * 0.19), p);
    if (inner != null) {
      final ip = Paint()..color = inner;
      c.drawRect(Rect.fromLTWH(w * 0.335, 0, w * 0.10, h), ip);
      c.drawRect(Rect.fromLTWH(0, h * 0.45, w, h * 0.10), ip);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(w * 0.29));

    canvas.save();
    canvas.clipRRect(rr);

    switch (code) {
      case 'EU':
        canvas.drawRect(rect, Paint()..color = const Color(0xFF003399));
        final starPaint = Paint()..color = const Color(0xFFFFCC00);
        final cx = w * 0.5;
        final cy = h * 0.5;
        final ringR = w * 0.30;
        final outerR = w * 0.058;
        final innerR = outerR * 0.42;
        for (var i = 0; i < 12; i++) {
          final a = (i * 30.0 - 90.0) * math.pi / 180.0;
          final sx = cx + ringR * math.cos(a);
          final sy = cy + ringR * math.sin(a);
          final star = Path();
          for (var j = 0; j < 10; j++) {
            final sa = (j * 36.0 - 90.0) * math.pi / 180.0;
            final sr = j.isEven ? outerR : innerR;
            final px = sx + sr * math.cos(sa);
            final py = sy + sr * math.sin(sa);
            if (j == 0) {
              star.moveTo(px, py);
            } else {
              star.lineTo(px, py);
            }
          }
          star.close();
          canvas.drawPath(star, starPaint);
        }
      case 'FI':
        _nordicCross(canvas, w, h, const Color(0xFFF6F8FA), const Color(0xFF003580));
      case 'SE':
        _nordicCross(canvas, w, h, const Color(0xFF006AA7), const Color(0xFFFECC00));
      case 'NO':
        _nordicCross(canvas, w, h, const Color(0xFFBA0C2F), Colors.white, const Color(0xFF00205B));
      case 'NL':
        _hStripes(canvas, w, h, const [Color(0xFFAE1C28), Color(0xFFF8F9FA), Color(0xFF21468B)]);
      case 'DE':
        _hStripes(canvas, w, h, const [Color(0xFF151515), Color(0xFFDD0000), Color(0xFFFFCE00)]);
      case 'RU':
        _hStripes(canvas, w, h, const [Color(0xFFF8F9FA), Color(0xFF0039A6), Color(0xFFD52B1E)]);
      case 'EE':
        _hStripes(canvas, w, h, const [Color(0xFF0072CE), Color(0xFF141414), Color(0xFFF8F9FA)]);
      case 'LT':
        _hStripes(canvas, w, h, const [Color(0xFFFDB913), Color(0xFF006A44), Color(0xFFC1272D)]);
      case 'AT':
        _hStripes(canvas, w, h, const [Color(0xFFED2939), Color(0xFFF8F9FA), Color(0xFFED2939)]);
      case 'UA':
        _hStripes(canvas, w, h, const [Color(0xFF0057B7), Color(0xFFFFD700)]);
      case 'PL':
        _hStripes(canvas, w, h, const [Color(0xFFF8F9FA), Color(0xFFDC143C)]);
      case 'LV':
        canvas.drawRect(rect, Paint()..color = const Color(0xFF9E3039));
        canvas.drawRect(Rect.fromLTWH(0, h * 0.40, w, h * 0.20), Paint()..color = Colors.white);
      case 'FR':
        _vStripes(canvas, w, h, const [Color(0xFF0055A4), Color(0xFFF8F9FA), Color(0xFFEF4135)]);
      case 'IT':
        _vStripes(canvas, w, h, const [Color(0xFF009246), Color(0xFFF8F9FA), Color(0xFFCE2B37)]);
      case 'ES':
        canvas.drawRect(rect, Paint()..color = const Color(0xFFC60B1E));
        canvas.drawRect(Rect.fromLTWH(0, h * 0.25, w, h * 0.50), Paint()..color = const Color(0xFFFFC400));
      case 'JP':
        canvas.drawRect(rect, Paint()..color = const Color(0xFFF6F7F8));
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.25, Paint()..color = const Color(0xFFBC002D));
      case 'CH':
        canvas.drawRect(rect, Paint()..color = const Color(0xFFD52B1E));
        final wp = Paint()..color = Colors.white;
        canvas.drawRect(Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w * 0.54, height: h * 0.18), wp);
        canvas.drawRect(Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w * 0.18, height: h * 0.54), wp);
      case 'TR':
        canvas.drawRect(rect, Paint()..color = const Color(0xFFE30A17));
        canvas.drawCircle(Offset(w * 0.46, h * 0.5), w * 0.22, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(w * 0.52, h * 0.5), w * 0.175, Paint()..color = const Color(0xFFE30A17));
        canvas.drawCircle(Offset(w * 0.67, h * 0.5), w * 0.058, Paint()..color = Colors.white);
      case 'KZ':
        canvas.drawRect(rect, Paint()..color = const Color(0xFF00AFCA));
        canvas.drawCircle(Offset(w * 0.5, h * 0.48), w * 0.18, Paint()..color = const Color(0xFFFEC50C));
      case 'SG':
        _hStripes(canvas, w, h, const [Color(0xFFEF3340), Color(0xFFF8F9FA)]);
        canvas.drawCircle(Offset(w * 0.30, h * 0.25), w * 0.13, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(w * 0.34, h * 0.25), w * 0.11, Paint()..color = const Color(0xFFEF3340));
      case 'CA':
        canvas.drawRect(rect, Paint()..color = Colors.white);
        canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.24, h), Paint()..color = const Color(0xFFD80621));
        canvas.drawRect(Rect.fromLTWH(w * 0.76, 0, w * 0.24, h), Paint()..color = const Color(0xFFD80621));
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.14, Paint()..color = const Color(0xFFD80621));
      case 'GB':
        canvas.drawRect(rect, Paint()..color = const Color(0xFF012169));
        final diagW = Paint()
          ..color = Colors.white
          ..strokeWidth = w * 0.20;
        final diagR = Paint()
          ..color = const Color(0xFFC8102E)
          ..strokeWidth = w * 0.09;
        canvas.drawLine(Offset.zero, Offset(w, h), diagW);
        canvas.drawLine(Offset(w, 0), Offset(0, h), diagW);
        canvas.drawLine(Offset.zero, Offset(w, h), diagR);
        canvas.drawLine(Offset(w, 0), Offset(0, h), diagR);
        final wp = Paint()..color = Colors.white;
        canvas.drawRect(Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w, height: h * 0.28), wp);
        canvas.drawRect(Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w * 0.28, height: h), wp);
        final rp = Paint()..color = const Color(0xFFC8102E);
        canvas.drawRect(Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w, height: h * 0.16), rp);
        canvas.drawRect(Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w * 0.16, height: h), rp);
      case 'US':
        for (var i = 0; i < 7; i++) {
          canvas.drawRect(
            Rect.fromLTWH(0, i * (h / 7), w, h / 7 + 0.5),
            Paint()..color = i.isEven ? const Color(0xFFB22234) : Colors.white,
          );
        }
        canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.48, h * 0.54), Paint()..color = const Color(0xFF3C3B6E));
        final dot = Paint()..color = Colors.white;
        for (var r = 0; r < 3; r++) {
          for (var c = 0; c < 3; c++) {
            canvas.drawCircle(Offset(w * (0.10 + c * 0.14), h * (0.12 + r * 0.15)), w * 0.025, dot);
          }
        }
    }

    // Soft glass dome reflection over top half of every flag badge
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h * 0.48),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x36FFFFFF), Color(0x00FFFFFF)],
        ).createShader(rect),
    );
    canvas.restore();

    // Specular outer rim
    canvas.drawRRect(
      rr.deflate(0.45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x66FFFFFF), Color(0x20FFFFFF)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _FlagSquirclePainter old) => old.code != code;
}

class ProtocolTag extends StatelessWidget {
  const ProtocolTag({super.key, required this.protocol});

  final ProxyProtocol protocol;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0x1BFFFFFF),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0x18FFFFFF), width: 0.6),
      ),
      child: Text(
        protocol.label,
        style: const TextStyle(
          fontSize: 9.8,
          fontWeight: FontWeight.w600,
          color: FlozColors.mintSoft,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// Frosted Apple Liquid Glass latency badge with calibrated 3-bar signal strength
/// for unified-delay RTT (Ice Cyan <150ms, Amber 150-349ms, Coral >=350ms / timeout).
class LatencyLabel extends StatelessWidget {
  const LatencyLabel({super.key, required this.pingMs});

  final int? pingMs;

  @override
  Widget build(BuildContext context) {
    final ms = pingMs;
    if (ms == null) {
      return const Text(
        '—',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: FlozColors.tertiary,
        ),
      );
    }

    final bool offline = ms < 0;
    final int bars = offline ? 0 : (ms < 150 ? 3 : (ms < 350 ? 2 : 1));
    final Color color = offline
        ? FlozColors.coral
        : (bars == 3
            ? FlozColors.mint
            : (bars == 2 ? FlozColors.amber : FlozColors.coral));

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1.0).animate(anim),
          child: child,
        ),
      ),
      child: Container(
        key: ValueKey(ms),
        padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3.5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: color.withValues(alpha: 0.34),
            width: 0.75,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (offline)
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                ),
              )
            else
              _SignalBars(activeBars: bars, color: color),
            const SizedBox(width: 5),
            Text(
              offline ? 'н/д' : '$ms мс',
              style: TextStyle(
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignalBars extends StatelessWidget {
  const _SignalBars({required this.activeBars, required this.color});

  final int activeBars;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const heights = [4.5, 7.5, 10.5];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(3, (i) {
        final lit = i < activeBars;
        return Container(
          width: 2.2,
          height: heights[i],
          margin: EdgeInsets.only(right: i == 2 ? 0 : 1.5),
          decoration: BoxDecoration(
            color: lit ? color : const Color(0x2EFFFFFF),
            borderRadius: BorderRadius.circular(1.2),
          ),
        );
      }),
    );
  }
}
