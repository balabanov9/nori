import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/native_status_bridge.dart';
import '../../services/update_service.dart';
import '../../theme/floz_theme.dart';
import 'floz_logo.dart';
import 'liquid_glass.dart';
import 'press_scale.dart';

/// Apple iOS 26 Liquid Glass in-app update dialog driven by [UpdateManifest]
/// from `https://updates.edgegrid.online/nori/latest`.
/// Streams real APK bytes, checks SHA-256 natively, and launches Android installer.
Future<void> showFlozUpdateSheet(
  BuildContext context, {
  UpdateManifest? manifest,
  VoidCallback? onConfirm,
}) {
  final data = manifest ?? UpdateManifest.previewSample();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: !data.mandatory,
    barrierLabel: 'Закрыть',
    barrierColor: const Color(0xB303060C),
    transitionDuration: const Duration(milliseconds: 260),
    transitionBuilder: (ctx, anim, _, child) {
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
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        type: MaterialType.transparency,
        child: FlozUpdateCard(manifest: data, onConfirm: onConfirm),
      ),
    ),
  );
}

class FlozUpdateCard extends StatefulWidget {
  const FlozUpdateCard({
    super.key,
    required this.manifest,
    this.onConfirm,
  });

  final UpdateManifest manifest;
  final VoidCallback? onConfirm;

  @override
  State<FlozUpdateCard> createState() => _FlozUpdateCardState();
}

class _FlozUpdateCardState extends State<FlozUpdateCard>
    with TickerProviderStateMixin {
  String _stage = 'idle'; // idle | downloading | ready | error
  double _realProgress = 0.0;
  bool _useRealDownload = false;
  String? _downloadedPath;
  String _statusLabel = 'Скачиваем обновление...';
  String _errorText = '';

  late final AnimationController _dlCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted && !_useRealDownload) {
        setState(() => _stage = 'ready');
        _shimmerCtrl.stop();
      }
    });
  late final AnimationController _shimmerCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );

  Future<void> _startDownload() async {
    if (widget.onConfirm != null) {
      widget.onConfirm!();
      return;
    }
    final m = widget.manifest;
    final realAvailable = !kIsWeb &&
        NativeStatusBridge.isSupported &&
        m.downloadUrl.isNotEmpty;

    if (!realAvailable) {
      _useRealDownload = false;
      setState(() {
        _stage = 'downloading';
        _statusLabel = 'Скачиваем обновление...';
      });
      _dlCtrl.forward(from: 0);
      _shimmerCtrl.repeat();
      return;
    }

    _useRealDownload = true;
    setState(() {
      _stage = 'downloading';
      _realProgress = 0;
      _errorText = '';
      _statusLabel = 'Скачиваем обновление...';
    });
    _shimmerCtrl.repeat();

    final path = await UpdateService.downloadApk(
      m,
      onProgress: (p, received, total) {
        if (!mounted) return;
        setState(() {
          _realProgress = p;
          if (total > 0) {
            final rMb = (received / 1000000).toStringAsFixed(1);
            final tMb = (total / 1000000).toStringAsFixed(1);
            _statusLabel = '$rMb / $tMb МБ';
          }
        });
      },
    );
    if (!mounted) return;
    _shimmerCtrl.stop();

    if (path == null) {
      setState(() {
        _stage = 'error';
        _errorText = 'Не удалось скачать APK. Проверьте интернет.';
      });
      return;
    }
    _downloadedPath = path;
    setState(() => _statusLabel = 'Проверяем SHA-256...');
    await _launchInstall(path);
  }

  Future<void> _launchInstall(String path) async {
    if (!widget.manifest.hasValidSha256) {
      setState(() {
        _stage = 'error';
        _errorText = 'Обновление отклонено: отсутствует корректная подпись SHA-256.';
      });
      return;
    }
    final res = await NativeStatusBridge.installApk(
      path: path,
      expectedSha256: widget.manifest.sha256,
    );
    if (!mounted) return;
    if (res == 'launched') {
      setState(() {
        _stage = 'ready';
        _statusLabel = 'Открыт установщик Android';
      });
    } else if (res == 'permission_needed') {
      setState(() {
        _stage = 'ready';
        _statusLabel = 'Разрешите установку и нажмите «Установить»';
      });
    } else {
      setState(() {
        _stage = 'error';
        _errorText = res.startsWith('error:') ? res.substring(6) : res;
      });
    }
  }

  @override
  void dispose() {
    _dlCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.manifest;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 364),
        child: LiquidGlass(
          borderRadius: 32,
          enableBlur: false,
          shadow: false,
          blur: 14,
          emeraldGlow: true,
          tint: const Color(0xEC162620),
          tintBottom: const Color(0xE60A110E),
          rimColor: const Color(0x66FFFFFF),
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Radiant vector logo centerpiece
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
                  const FlozLogoMark(size: 40),
                ],
              ),
              const SizedBox(height: 8),

              // Authentic Apple iOS 26 Liquid Glass capsule badge
              LiquidGlass(
                borderRadius: 99,
                blur: 18,
                shadow: false,
                tint: const Color(0x2E38BDF8),
                tintBottom: const Color(0x140284C7),
                rimColor: const Color(0x66BAE6FD),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5.5),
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
                            color: FlozColors.mint.withValues(alpha: 0.78),
                            blurRadius: 7,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'НОВАЯ ВЕРСИЯ · ${m.version}',
                      style: const TextStyle(
                        fontSize: 10.6,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.65,
                        color: FlozColors.mintSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              Text(
                m.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: FlozColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                m.sizeLabel.isNotEmpty
                    ? 'Nori ${m.version} · ${m.sizeLabel}'
                    : 'Nori ${m.version}',
                style: const TextStyle(
                  fontSize: 13,
                  color: FlozColors.secondary,
                ),
              ),
              const SizedBox(height: 18),

              // Dynamic API-driven changelog with bespoke vector glass icons
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0x16FFFFFF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0x1EFFFFFF), width: 0.8),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < m.notes.length; i++) ...[
                      if (i > 0)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 9),
                          child: Divider(color: Color(0x14FFFFFF)),
                        ),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: Duration(milliseconds: 280 + i * 65),
                        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                        builder: (_, v, child) => Transform.translate(
                          offset: Offset(0, (1 - v) * 8),
                          child: child,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _UpdateVectorBadge(iconKey: m.notes[i].icon, size: 38),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.notes[i].title,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: FlozColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 1.5),
                                  Text(
                                    m.notes[i].description,
                                    style: const TextStyle(
                                      fontSize: 11.8,
                                      color: FlozColors.secondary,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),

              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                switchInCurve: Curves.easeOutBack,
                child: _stage == 'downloading'
                    ? AnimatedBuilder(
                        key: const ValueKey('dl'),
                        animation: Listenable.merge([_dlCtrl, _shimmerCtrl]),
                        builder: (_, __) {
                          final p = _useRealDownload
                              ? _realProgress
                              : Curves.easeInOutCubic.transform(_dlCtrl.value);
                          return Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _statusLabel,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: FlozColors.mintSoft,
                                    ),
                                  ),
                                  Text(
                                    '${(p * 100).round()}%',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: FlozColors.mint,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 9),
                              _LiquidProgressBar(
                                value: p,
                                shimmer: _shimmerCtrl.value,
                              ),
                              const SizedBox(height: 14),
                            ],
                          );
                        },
                      )
                    : _stage == 'ready'
                        ? PressScale(
                            key: const ValueKey('ready'),
                            scale: 0.965,
                            onTap: _downloadedPath != null
                                ? () => _launchInstall(_downloadedPath!)
                                : null,
                            child: SizedBox(
                              width: double.infinity,
                              height: 49,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: FlozColors.mint.withValues(alpha: 0.18),
                                  border: Border.all(color: FlozColors.mint, width: 1.2),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: FlozColors.mint,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        _downloadedPath != null
                                            ? 'Установить'
                                            : 'Готово к установке',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: FlozColors.mintSoft,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : _stage == 'error'
                            ? Column(
                                key: const ValueKey('err'),
                                children: [
                                  Text(
                                    _errorText,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12.2,
                                      color: FlozColors.coral,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  PressScale(
                                    scale: 0.965,
                                    onTap: _startDownload,
                                    child: SizedBox(
                                      width: double.infinity,
                                      height: 46,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(15),
                                          color: FlozColors.mintTint,
                                          border: Border.all(color: FlozColors.mint),
                                        ),
                                        child: const Center(
                                          child: Text(
                                            'Повторить',
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w600,
                                              color: FlozColors.mintSoft,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : PressScale(
                                key: const ValueKey('btn'),
                                scale: 0.965,
                                onTap: _startDownload,
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 49,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      gradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF7DD3FC),
                                          FlozColors.mint,
                                          Color(0xFF0284C7),
                                        ],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: FlozColors.mint.withValues(alpha: 0.34),
                                          blurRadius: 18,
                                          offset: const Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    child: const Center(
                                      child: Text(
                                        'Обновить сейчас',
                                        style: TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF041320),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
              ),
              if (!m.mandatory) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(
                    'Позже',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: FlozColors.secondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Silky 60 FPS iOS-style liquid emerald progress bar with sliding specular sheen.
class _LiquidProgressBar extends StatelessWidget {
  const _LiquidProgressBar({required this.value, required this.shimmer});

  final double value;
  final double shimmer;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 9,
      decoration: BoxDecoration(
        color: const Color(0x1CFFFFFF),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: const Color(0x18FFFFFF), width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (_, box) {
          final fillW = (box.maxWidth * value.clamp(0.0, 1.0));
          return Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: fillW,
              height: 9,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF0284C7),
                    FlozColors.mint,
                    FlozColors.mintSoft,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: FlozColors.mint.withValues(alpha: 0.55),
                    blurRadius: 10,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Sliding soft light wave sweeping across the active bar
                  FractionallySizedBox(
                    widthFactor: 0.42,
                    alignment: Alignment(-1.6 + shimmer * 3.2, 0),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0x00FFFFFF),
                            Color(0x66FFFFFF),
                            Color(0x00FFFFFF),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Custom-painted glossy Apple-style vector badges for API update notes.
class _UpdateVectorBadge extends StatelessWidget {
  const _UpdateVectorBadge({required this.iconKey, this.size = 38});

  final String iconKey;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _UpdateBadgePainter(iconKey)),
    );
  }
}

class _UpdateBadgePainter extends CustomPainter {
  const _UpdateBadgePainter(this.key);

  final String key;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(w * 0.30));

    final List<Color> bgColors;
    switch (key) {
      case 'speed':
        bgColors = const [Color(0xFF38BDF8), Color(0xFF0284C7)];
      case 'island':
        bgColors = const [Color(0xFF42AEFF), Color(0xFF1A5BA6)];
      case 'security':
        bgColors = const [Color(0xFF27D7B2), Color(0xFF0F766E)];
      case 'network':
        bgColors = const [Color(0xFF5A8BFF), Color(0xFF29489E)];
      case 'fix':
        bgColors = const [Color(0xFFFFB84D), Color(0xFFD06A1B)];
      default:
        bgColors = const [Color(0xFFB18CFF), Color(0xFF5F3EC4)];
    }

    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: bgColors,
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawOval(
      Rect.fromLTWH(-w * 0.1, -h * 0.38, w * 1.2, h * 0.78),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x4DFFFFFF), Color(0x00FFFFFF)],
        ).createShader(rect),
    );
    canvas.restore();

    canvas.drawRRect(
      rr.deflate(0.45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x70FFFFFF), Color(0x16FFFFFF)],
        ).createShader(rect),
    );

    final white = Paint()
      ..color = Colors.white
      ..isAntiAlias = true;

    switch (key) {
      case 'speed':
        final shield = Path()
          ..moveTo(w * 0.50, h * 0.21)
          ..lineTo(w * 0.74, h * 0.30)
          ..lineTo(w * 0.72, h * 0.53)
          ..quadraticBezierTo(w * 0.70, h * 0.70, w * 0.50, h * 0.80)
          ..quadraticBezierTo(w * 0.30, h * 0.70, w * 0.28, h * 0.53)
          ..lineTo(w * 0.26, h * 0.30)
          ..close();
        canvas.drawPath(shield, white);
        final bolt = Path()
          ..moveTo(w * 0.52, h * 0.34)
          ..lineTo(w * 0.40, h * 0.52)
          ..lineTo(w * 0.49, h * 0.52)
          ..lineTo(w * 0.46, h * 0.67)
          ..lineTo(w * 0.60, h * 0.48)
          ..lineTo(w * 0.51, h * 0.48)
          ..close();
        canvas.drawPath(bolt, Paint()..color = const Color(0xFF0284C7));

      case 'island':
        final frame = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w * 0.5, h * 0.52), width: w * 0.54, height: h * 0.62),
          Radius.circular(w * 0.12),
        );
        canvas.drawRRect(
          frame,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.055,
        );
        final pill = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w * 0.5, h * 0.36), width: w * 0.34, height: h * 0.13),
          Radius.circular(w * 0.08),
        );
        canvas.drawRRect(pill, Paint()..color = const Color(0xFF081421));
        canvas.drawCircle(
          Offset(w * 0.40, h * 0.36),
          w * 0.032,
          Paint()..color = FlozColors.mint,
        );

      case 'security':
        final lockBody = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.31, h * 0.46, w * 0.38, h * 0.30),
          Radius.circular(w * 0.08),
        );
        canvas.drawArc(
          Rect.fromLTWH(w * 0.36, h * 0.25, w * 0.28, h * 0.28),
          3.1416,
          3.1416,
          false,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.065
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawRRect(lockBody, white);

      default:
        void drawStar(Offset center, double r) {
          final p = Path()
            ..moveTo(center.dx, center.dy - r)
            ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
            ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
            ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
            ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
            ..close();
          canvas.drawPath(p, white);
        }
        drawStar(Offset(w * 0.43, h * 0.54), w * 0.25);
        drawStar(Offset(w * 0.69, h * 0.31), w * 0.125);
    }
  }

  @override
  bool shouldRepaint(covariant _UpdateBadgePainter old) => old.key != key;
}
