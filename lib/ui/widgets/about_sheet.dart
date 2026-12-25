import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/error_reporter.dart';
import '../../services/native_status_bridge.dart';
import '../../theme/floz_theme.dart';
import 'floz_logo.dart';
import 'liquid_glass.dart';
import 'press_scale.dart';

/// Clean Apple iOS 26 Liquid Glass "About Nori" modal.
/// Tapping the Version row 7 times unlocks hidden Developer Mode in Settings.
Future<void> showFlozAboutSheet(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Закрыть',
    barrierColor: const Color(0xBA03060C),
    transitionDuration: const Duration(milliseconds: 260),
    transitionBuilder: (_, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.14),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
            child: RepaintBoundary(child: child),
          ),
        ),
      );
    },
    pageBuilder: (_, _, _) => const SafeArea(
      child: Center(
        child: Material(
          type: MaterialType.transparency,
          child: FlozAboutCard(),
        ),
      ),
    ),
  );
}

class FlozAboutCard extends StatefulWidget {
  const FlozAboutCard({super.key});

  @override
  State<FlozAboutCard> createState() => _FlozAboutCardState();
}

class _FlozAboutCardState extends State<FlozAboutCard> {
  int _versionTaps = 0;

  void _copy(String value, String toast) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(toast)));
  }

  Future<void> _onVersionTap() async {
    final reporter = ErrorReportService.instance;
    if (reporter.devModeEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Режим разработчика уже включён')),
      );
      return;
    }
    _versionTaps++;
    if (_versionTaps >= 7) {
      _versionTaps = 0;
      HapticFeedback.mediumImpact();
      await reporter.setDevModeEnabled(true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Режим разработчика включён — откройте «Опции»'),
        ),
      );
    } else if (_versionTaps >= 4) {
      HapticFeedback.selectionClick();
      final left = 7 - _versionTaps;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 900),
          content: Text('До режима разработчика: $left'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final buildArch = NativeStatusBridge.isSupported
        ? '${FlozAppInfo.buildNumber} · arm64-v8a'
        : kIsWeb
            ? '${FlozAppInfo.buildNumber} · Web'
            : '${FlozAppInfo.buildNumber}';
    final platformLabel = NativeStatusBridge.isSupported
        ? 'Android'
        : kIsWeb
            ? 'Веб-версия'
            : defaultTargetPlatform.name;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 362),
        child: LiquidGlass(
          borderRadius: 32,
          enableBlur: false,
          shadow: false,
          emeraldGlow: true,
          tint: const Color(0xED132238),
          tintBottom: const Color(0xF709111C),
          rimColor: const Color(0x66CFEAFF),
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            FlozColors.mint.withValues(alpha: 0.34),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    const FlozLogoMark(size: 46),
                  ],
                ),
                const SizedBox(height: 8),
                LiquidGlass(
                  borderRadius: 99,
                  blur: 18,
                  shadow: false,
                  tint: const Color(0x2E38BDF8),
                  tintBottom: const Color(0x160284C7),
                  rimColor: const Color(0x66BCE8FF),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: FlozColors.mint,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: FlozColors.mint.withValues(alpha: 0.8),
                              blurRadius: 7,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      const Text(
                        'OPEN-SOURCE · MIT · v${FlozAppInfo.version}',
                        style: TextStyle(
                          fontSize: 9.8,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.55,
                          color: FlozColors.mintSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 11),
                const Text(
                  'Nori',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: FlozColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  'Независимый VPN-клиент с открытым кодом',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.6,
                    color: FlozColors.secondary,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0x12FFFFFF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x1FFFFFFF), width: 0.8),
                  ),
                  child: Column(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _onVersionTap,
                        child: const _AboutRow(
                          label: 'Версия',
                          value: FlozAppInfo.version,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Divider(color: Color(0x14FFFFFF)),
                      ),
                      _AboutRow(label: 'Сборка', value: buildArch),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Divider(color: Color(0x14FFFFFF)),
                      ),
                      const _AboutRow(label: 'Движок', value: FlozAppInfo.coreVersion),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Divider(color: Color(0x14FFFFFF)),
                      ),
                      _AboutRow(label: 'Платформа', value: platformLabel),
                    ],
                  ),
                ),
                const SizedBox(height: 11),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0x1E38BDF8), Color(0x0E0E1A2A)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x3638BDF8), width: 0.9),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: CustomPaint(painter: _OpenSourceBadgePainter()),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ОТКРЫТЫЙ ИСХОДНЫЙ КОД',
                              style: TextStyle(
                                fontSize: 9.4,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.7,
                                color: FlozColors.mintMid,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Nori · MIT License',
                              style: TextStyle(
                                fontSize: 13.8,
                                fontWeight: FontWeight.w700,
                                color: FlozColors.ink,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Независимый клиент на Xray-core + hev-socks5-tunnel. Без телеметрии по умолчанию, без скрытых ключей. Не связан с официальными клиентами сторонних сервисов.',
                              style: TextStyle(
                                fontSize: 11.2,
                                height: 1.35,
                                color: FlozColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: PressScale(
                        scale: 0.96,
                        onTap: () => _copy(
                          FlozAppInfo.githubUrl,
                          'Ссылка на GitHub скопирована',
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0x14FFFFFF),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: const Color(0x22FFFFFF),
                              width: 0.8,
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.code_rounded, size: 15, color: FlozColors.mintMid),
                              SizedBox(width: 6),
                              Text(
                                'GitHub',
                                style: TextStyle(
                                  fontSize: 12.4,
                                  fontWeight: FontWeight.w600,
                                  color: FlozColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PressScale(
                        scale: 0.96,
                        onTap: () => _copy(
                          FlozAppInfo.docsUrl,
                          'Ссылка на инструкцию скопирована',
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0x14FFFFFF),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: const Color(0x22FFFFFF),
                              width: 0.8,
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.menu_book_rounded, size: 14, color: FlozColors.mintMid),
                              SizedBox(width: 6),
                              Text(
                                'Инструкция',
                                style: TextStyle(
                                  fontSize: 12.4,
                                  fontWeight: FontWeight.w600,
                                  color: FlozColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  '© 2026 Nori Contributors · MIT License\nИсходный код открыт · 7 нажатий на «Версия» открывают режим разработчика',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.1,
                    height: 1.38,
                    color: FlozColors.tertiary,
                  ),
                ),
                const SizedBox(height: 14),
                PressScale(
                  scale: 0.96,
                  onTap: () => Navigator.of(context).pop(),
                  child: SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
                        ),
                        border: Border.all(
                          color: const Color(0x52FFFFFF),
                          width: 0.9,
                        ),
                      ),
                      child: const Center(
                        child: Text(
                          'Готово',
                          style: TextStyle(
                            fontSize: 14.8,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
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

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.4, color: FlozColors.secondary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.4,
              fontWeight: FontWeight.w600,
              color: FlozColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _OpenSourceBadgePainter extends CustomPainter {
  const _OpenSourceBadgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(w * 0.30));

    canvas.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF38BDF8), Color(0xFF0369A1)],
        ).createShader(rect),
    );

    canvas.drawRRect(
      rr.deflate(0.45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..color = const Color(0x70FFFFFF),
    );

    final stroke = Paint()
      ..color = Colors.white
      ..strokeWidth = w * 0.11
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.31, h * 0.72), Offset(w * 0.31, h * 0.28), stroke);
    canvas.drawLine(Offset(w * 0.69, h * 0.72), Offset(w * 0.69, h * 0.28), stroke);
    canvas.drawLine(Offset(w * 0.31, h * 0.28), Offset(w * 0.69, h * 0.72), stroke);
  }

  @override
  bool shouldRepaint(covariant _OpenSourceBadgePainter old) => false;
}
