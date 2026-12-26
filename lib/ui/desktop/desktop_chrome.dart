import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/floz_theme.dart';

String formatSpeedBps(int bytesPerSec) {
  if (bytesPerSec <= 0) return '0 КБ/с';
  const kb = 1024.0;
  const mb = 1024.0 * 1024.0;
  if (bytesPerSec >= mb) {
    return '${(bytesPerSec / mb).toStringAsFixed(1)} МБ/с';
  }
  return '${(bytesPerSec / kb).toStringAsFixed(0)} КБ/с';
}

String formatTrafficBytes(int bytes) {
  if (bytes <= 0) return '0 МБ';
  const kb = 1024.0;
  const mb = 1024.0 * 1024.0;
  const gb = 1024.0 * 1024.0 * 1024.0;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} ГБ';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} МБ';
  return '${(bytes / kb).toStringAsFixed(0)} КБ';
}

/// Deep Sapphire × Ice Cyan macOS-style ambient glass background canvas.
class DesktopAmbientCanvas extends StatelessWidget {
  const DesktopAmbientCanvas({super.key, this.connected = false});

  final bool connected;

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
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF060B14),
                    Color(0xFF070E1A),
                    Color(0xFF04070D),
                  ],
                ),
              ),
            ),
            // Top-left luminous sapphire aura behind the macOS sidebar
            const Positioned(
              top: -120,
              left: -90,
              width: 420,
              height: 420,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0x280284C7), Colors.transparent],
                  ),
                ),
              ),
            ),
            // Center-right ice cyan glow that intensifies smoothly when VPN connects
            AnimatedOpacity(
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutCubic,
              opacity: connected ? 1.0 : 0.45,
              child: const Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: -60,
                    right: -80,
                    width: 480,
                    height: 480,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [Color(0x2638BDF8), Colors.transparent],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -140,
                    left: 260,
                    width: 440,
                    height: 360,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [Color(0x1C7DD3FC), Colors.transparent],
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

/// Refined Apple macOS Liquid Glass card surface with top specular rim.
class DesktopGlassCard extends StatelessWidget {
  const DesktopGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 20,
    this.highlighted = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: highlighted
              ? const [Color(0x261B3554), Color(0x140A1526)]
              : const [Color(0x1E152236), Color(0x140A111D)],
        ),
        border: Border.all(
          color: highlighted
              ? FlozColors.mint.withValues(alpha: 0.40)
              : const Color(0x24FFFFFF),
          width: 0.95,
        ),
        boxShadow: [
          const BoxShadow(
            color: Color(0x36000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
          if (highlighted)
            BoxShadow(
              color: FlozColors.mint.withValues(alpha: 0.14),
              blurRadius: 24,
              spreadRadius: -4,
            ),
        ],
      ),
      child: child,
    );
  }
}

/// Authentic macOS Traffic Light controls (Close / Minimize / Maximize) with hover icons.
class MacTrafficLights extends StatefulWidget {
  const MacTrafficLights({
    super.key,
    required this.onClose,
    required this.onMinimize,
    required this.onMaximize,
  });

  final VoidCallback onClose;
  final VoidCallback onMinimize;
  final VoidCallback onMaximize;

  @override
  State<MacTrafficLights> createState() => _MacTrafficLightsState();
}

class _MacTrafficLightsState extends State<MacTrafficLights> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dot(const Color(0xFFFF5F57), Icons.close_rounded, widget.onClose, 'Скрыть в трей'),
          const SizedBox(width: 8),
          _dot(const Color(0xFFFEBC2E), Icons.remove_rounded, widget.onMinimize, 'Свернуть'),
          const SizedBox(width: 8),
          _dot(const Color(0xFF28C840), Icons.open_in_full_rounded, widget.onMaximize, 'Развернуть'),
        ],
      ),
    );
  }

  Widget _dot(Color color, IconData icon, VoidCallback onTap, String tip) {
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 500),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 12.5,
          height: 12.5,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.black.withValues(alpha: 0.22),
              width: 0.6,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.35),
                blurRadius: 4,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: _hovered
              ? Icon(icon, size: 8.5, color: const Color(0xCC1E1212))
              : null,
        ),
      ),
    );
  }
}

/// Smooth live Download / Upload sparkline area chart in Apple Ice Cyan palette.
class DesktopSpeedChart extends StatelessWidget {
  const DesktopSpeedChart({
    super.key,
    required this.history,
    this.height = 112,
  });

  final List<(int down, int up)> history;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SpeedChartPainter(history),
      ),
    );
  }
}

class _SpeedChartPainter extends CustomPainter {
  _SpeedChartPainter(this.history);

  final List<(int down, int up)> history;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0 || history.length < 2) return;

    // Subtle macOS horizontal guide lines
    final gridPaint = Paint()
      ..color = const Color(0x14FFFFFF)
      ..strokeWidth = 0.7;
    for (final frac in const [0.25, 0.55, 0.85]) {
      canvas.drawLine(Offset(0, h * frac), Offset(w, h * frac), gridPaint);
    }

    int maxVal = 64 * 1024; // minimum 64 KB/s scale so idle line stays calm
    for (final (d, u) in history) {
      if (d > maxVal) maxVal = d;
      if (u > maxVal) maxVal = u;
    }
    final topScale = maxVal * 1.18;

    void drawSeries(List<int> values, Color stroke, Color fillTop) {
      final path = Path();
      final fillPath = Path();
      final stepX = w / (values.length - 1);
      final pts = <Offset>[];
      for (int i = 0; i < values.length; i++) {
        final x = i * stepX;
        final ratio = (values[i] / topScale).clamp(0.0, 1.0);
        final y = h - 6 - ratio * (h - 14);
        pts.add(Offset(x, y));
      }

      path.moveTo(pts.first.dx, pts.first.dy);
      fillPath.moveTo(pts.first.dx, h);
      fillPath.lineTo(pts.first.dx, pts.first.dy);

      for (int i = 0; i < pts.length - 1; i++) {
        final p0 = pts[i];
        final p1 = pts[i + 1];
        final cx = (p0.dx + p1.dx) / 2;
        path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
        fillPath.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
      }

      fillPath.lineTo(pts.last.dx, h);
      fillPath.close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fillTop, fillTop.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, w, h));
      canvas.drawPath(fillPath, fillPaint);

      final linePaint = Paint()
        ..color = stroke
        ..strokeWidth = 2.1
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      canvas.drawPath(path, linePaint);

      // Glowing live endpoint dot
      final last = pts.last;
      if (values.last > 0) {
        canvas.drawCircle(
          last,
          4.5,
          Paint()..color = stroke.withValues(alpha: 0.30),
        );
        canvas.drawCircle(last, 2.4, Paint()..color = stroke);
      }
    }

    drawSeries(
      history.map((e) => e.$2).toList(),
      const Color(0xFF93C5FD),
      const Color(0x2893C5FD),
    );
    drawSeries(
      history.map((e) => e.$1).toList(),
      FlozColors.mint,
      const Color(0x3D38BDF8),
    );
  }

  @override
  bool shouldRepaint(covariant _SpeedChartPainter oldDelegate) =>
      oldDelegate.history != history;
}

/// Clean macOS pill button with subtle hover tint.
class DesktopPillButton extends StatefulWidget {
  const DesktopPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.accent,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? accent;

  @override
  State<DesktopPillButton> createState() => _DesktopPillButtonState();
}

class _DesktopPillButtonState extends State<DesktopPillButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.accent ?? FlozColors.mint;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            color: widget.active
                ? c.withValues(alpha: _hover ? 0.28 : 0.20)
                : (_hover ? const Color(0x1EFFFFFF) : const Color(0x12FFFFFF)),
            border: Border.all(
              color: widget.active
                  ? c.withValues(alpha: 0.52)
                  : const Color(0x22FFFFFF),
              width: 0.85,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 14.5,
                color: widget.active ? c : FlozColors.secondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    color: widget.active ? FlozColors.ink : FlozColors.secondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Subtle helper to avoid unused math warning while keeping utility clean.
double clampDesktopWidth(double w, double minW, double maxW) =>
    math.max(minW, math.min(maxW, w));
