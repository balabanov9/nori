import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Crisp custom-painted authentic brand icons for the service availability checker.
class ServiceBrandIcon extends StatelessWidget {
  const ServiceBrandIcon({super.key, required this.id, this.size = 34});

  final String id;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _BrandPainter(id)),
    );
  }
}

class _BrandPainter extends CustomPainter {
  const _BrandPainter(this.id);

  final String id;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(w * 0.28),
    );

    switch (id) {
      case 'youtube':
        _paintYouTube(canvas, rrect, w, h);
      case 'telegram':
        _paintTelegram(canvas, rrect, w, h);
      case 'instagram':
        _paintInstagram(canvas, rrect, w, h);
      case 'discord':
        _paintDiscord(canvas, rrect, w, h);
      case 'chatgpt':
        _paintChatGpt(canvas, rrect, w, h);
      case 'google':
        _paintGoogle(canvas, rrect, w, h);
      case 'x':
        _paintX(canvas, rrect, w, h);
      case 'yandex':
        _paintYandex(canvas, rrect, w, h);
      default:
        canvas.drawRRect(rrect, Paint()..color = const Color(0xFF28342F));
    }

    // Subtle glass specular rim on every icon badge
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x55FFFFFF), Color(0x0DFFFFFF)],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rrect.deflate(0.4), rim);
  }

  void _paintYouTube(Canvas c, RRect rr, double w, double h) {
    c.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF1A3E), Color(0xFFD90027)],
        ).createShader(Offset.zero & Size(w, h)),
    );
    // White rounded pill body
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w * 0.68, height: h * 0.48),
      Radius.circular(w * 0.14),
    );
    c.drawRRect(pill, Paint()..color = Colors.white);
    // Red play triangle inside pill
    final play = Path()
      ..moveTo(w * 0.435, h * 0.385)
      ..lineTo(w * 0.615, h * 0.50)
      ..lineTo(w * 0.435, h * 0.615)
      ..close();
    c.drawPath(play, Paint()..color = const Color(0xFFFF0033));
  }

  void _paintTelegram(Canvas c, RRect rr, double w, double h) {
    c.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF37AEE2), Color(0xFF1E96C8)],
        ).createShader(Offset.zero & Size(w, h)),
    );
    // Iconic Telegram paper plane
    final wing = Path()
      ..moveTo(w * 0.21, h * 0.50)
      ..lineTo(w * 0.76, h * 0.29)
      ..lineTo(w * 0.66, h * 0.74)
      ..lineTo(w * 0.48, h * 0.61)
      ..lineTo(w * 0.39, h * 0.69)
      ..lineTo(w * 0.41, h * 0.56)
      ..close();
    c.drawPath(wing, Paint()..color = Colors.white);
    final fold = Path()
      ..moveTo(w * 0.41, h * 0.56)
      ..lineTo(w * 0.67, h * 0.36)
      ..lineTo(w * 0.48, h * 0.61)
      ..close();
    c.drawPath(fold, Paint()..color = const Color(0xFFD2EBF7));
    final under = Path()
      ..moveTo(w * 0.39, h * 0.69)
      ..lineTo(w * 0.48, h * 0.61)
      ..lineTo(w * 0.42, h * 0.58)
      ..close();
    c.drawPath(under, Paint()..color = const Color(0xFFA8D5EA));
  }

  void _paintInstagram(Canvas c, RRect rr, double w, double h) {
    c.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          stops: [0.0, 0.32, 0.65, 1.0],
          colors: [
            Color(0xFFFEDA75),
            Color(0xFFFA7E1E),
            Color(0xFFD62976),
            Color(0xFF4F5BD5),
          ],
        ).createShader(Offset.zero & Size(w, h)),
    );
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.068;
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.5), width: w * 0.56, height: h * 0.56),
      Radius.circular(w * 0.16),
    );
    c.drawRRect(box, stroke);
    c.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.13, stroke);
    c.drawCircle(Offset(w * 0.66, h * 0.34), w * 0.036, Paint()..color = Colors.white);
  }

  void _paintDiscord(Canvas c, RRect rr, double w, double h) {
    c.drawRRect(rr, Paint()..color = const Color(0xFF5865F2));
    // Simplified authentic Clyde mascot silhouette
    final body = Path()
      ..moveTo(w * 0.33, h * 0.33)
      ..quadraticBezierTo(w * 0.50, h * 0.28, w * 0.67, h * 0.33)
      ..quadraticBezierTo(w * 0.78, h * 0.45, w * 0.78, h * 0.63)
      ..quadraticBezierTo(w * 0.70, h * 0.71, w * 0.62, h * 0.72)
      ..lineTo(w * 0.58, h * 0.65)
      ..quadraticBezierTo(w * 0.50, h * 0.67, w * 0.42, h * 0.65)
      ..lineTo(w * 0.38, h * 0.72)
      ..quadraticBezierTo(w * 0.30, h * 0.71, w * 0.22, h * 0.63)
      ..quadraticBezierTo(w * 0.22, h * 0.45, w * 0.33, h * 0.33)
      ..close();
    c.drawPath(body, Paint()..color = Colors.white);
    c.drawOval(
      Rect.fromCenter(center: Offset(w * 0.405, h * 0.525), width: w * 0.115, height: h * 0.135),
      Paint()..color = const Color(0xFF5865F2),
    );
    c.drawOval(
      Rect.fromCenter(center: Offset(w * 0.595, h * 0.525), width: w * 0.115, height: h * 0.135),
      Paint()..color = const Color(0xFF5865F2),
    );
  }

  void _paintChatGpt(Canvas c, RRect rr, double w, double h) {
    c.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF14B98F), Color(0xFF0E8F6E)],
        ).createShader(Offset.zero & Size(w, h)),
    );
    // Clean geometric 6-petal OpenAI knot
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.056
      ..strokeJoin = StrokeJoin.round;
    c.save();
    c.translate(w * 0.5, h * 0.5);
    for (var i = 0; i < 6; i++) {
      c.save();
      c.rotate(i * math.pi / 3);
      final petal = RRect.fromRectAndRadius(
        Rect.fromLTWH(-w * 0.075, -h * 0.285, w * 0.15, h * 0.30),
        Radius.circular(w * 0.075),
      );
      c.drawRRect(petal, p);
      c.restore();
    }
    c.restore();
  }

  void _paintGoogle(Canvas c, RRect rr, double w, double h) {
    c.drawRRect(rr, Paint()..color = Colors.white);
    final rect = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.5),
      width: w * 0.54,
      height: h * 0.54,
    );
    final sw = w * 0.125;
    Paint arcPaint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.butt;

    // Red top
    c.drawArc(rect, -math.pi * 0.85, math.pi * 0.56, false, arcPaint(const Color(0xFFEA4335)));
    // Yellow left
    c.drawArc(rect, math.pi * 0.72, math.pi * 0.44, false, arcPaint(const Color(0xFFFBBC05)));
    // Green bottom
    c.drawArc(rect, math.pi * 0.20, math.pi * 0.54, false, arcPaint(const Color(0xFF34A853)));
    // Blue right
    c.drawArc(rect, -math.pi * 0.05, math.pi * 0.30, false, arcPaint(const Color(0xFF4285F4)));
    // Blue crossbar
    c.drawLine(
      Offset(w * 0.50, h * 0.50),
      Offset(w * 0.795, h * 0.50),
      arcPaint(const Color(0xFF4285F4)),
    );
  }

  void _paintX(Canvas c, RRect rr, double w, double h) {
    c.drawRRect(rr, Paint()..color = const Color(0xFF0A0B0C));
    // Crisp iconic X double-bar mark
    final thick = Path()
      ..moveTo(w * 0.24, h * 0.24)
      ..lineTo(w * 0.36, h * 0.24)
      ..lineTo(w * 0.76, h * 0.76)
      ..lineTo(w * 0.64, h * 0.76)
      ..close();
    c.drawPath(thick, Paint()..color = Colors.white);
    final slash = Paint()
      ..color = Colors.white
      ..strokeWidth = w * 0.068
      ..strokeCap = StrokeCap.square;
    c.drawLine(Offset(w * 0.73, h * 0.25), Offset(w * 0.27, h * 0.75), slash);
  }

  void _paintYandex(Canvas c, RRect rr, double w, double h) {
    c.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF4D2E), Color(0xFFE62E14)],
        ).createShader(Offset.zero & Size(w, h)),
    );
    final tp = TextPainter(
      text: TextSpan(
        text: 'Я',
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: w * 0.60,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset((w - tp.width) / 2, (h - tp.height) / 2 + h * 0.02));
  }

  @override
  bool shouldRepaint(covariant _BrandPainter old) => old.id != id;
}
