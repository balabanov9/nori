import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/error_reporter.dart';
import '../../theme/floz_theme.dart';
import 'liquid_glass.dart';
import 'press_scale.dart';

/// Shows the iOS 26 Liquid Glass crash / error reporting modal.
/// Automatically protects against nested/looping error dialogs via [ErrorReportService.isModalOpen].
Future<void> showFlozErrorReportSheet(
  BuildContext context, {
  required ErrorReportDraft draft,
  ErrorReportService? service,
}) async {
  final reporter = service ?? ErrorReportService.instance;
  if (reporter.isModalOpen) return;
  reporter.isModalOpen = true;
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Закрыть',
      barrierColor: const Color(0xB8030505),
      transitionDuration: const Duration(milliseconds: 240),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: const Cubic(0.22, 1.0, 0.36, 1.0),
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: RepaintBoundary(child: child),
          ),
        );
      },
      pageBuilder: (ctx, _, __) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Center(
            child: Material(
              type: MaterialType.transparency,
              child: FlozErrorReportCard(draft: draft, service: reporter),
            ),
          ),
        ),
      ),
    );
  } finally {
    reporter.isModalOpen = false;
  }
}

class FlozErrorReportCard extends StatefulWidget {
  const FlozErrorReportCard({
    super.key,
    required this.draft,
    this.service,
  });

  final ErrorReportDraft draft;
  final ErrorReportService? service;

  @override
  State<FlozErrorReportCard> createState() => _FlozErrorReportCardState();
}

class _FlozErrorReportCardState extends State<FlozErrorReportCard> {
  final _commentCtrl = TextEditingController();
  bool _showDetails = false;
  String _stage = 'idle'; // idle | sending | sent | offline
  String _resultMsg = '';
  String? _reportId;

  ErrorReportService get _reporter => widget.service ?? ErrorReportService.instance;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_stage == 'sending') return;
    widget.draft.userComment = _commentCtrl.text.trim();
    setState(() => _stage = 'sending');
    final res = await _reporter.sendReport(widget.draft);
    if (!mounted) return;
    setState(() {
      _stage = res.ok ? 'sent' : 'offline';
      _resultMsg = res.statusMessage;
      _reportId = res.reportId;
    });
  }

  Future<void> _copyReport() async {
    widget.draft.userComment = _commentCtrl.text.trim();
    await Clipboard.setData(ClipboardData(text: widget.draft.toPlainText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Отчёт скопирован (ключи скрыты)')),
    );
  }

  String _contextSummary() {
    final c = widget.draft.appContext;
    final parts = <String>[];
    final st = c['status'];
    if (st == 'connected') {
      parts.add('Подключён');
    } else if (st == 'connecting') {
      parts.add('Подключение');
    } else if (st == 'disconnected') {
      parts.add('Отключён');
    }
    final country = c['country'];
    if (country != null && country.isNotEmpty) parts.add(country);
    final proto = c['protocol'];
    if (proto != null && proto.isNotEmpty) parts.add(proto.toUpperCase());
    return parts.isEmpty ? '—' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final abi = d.deviceInfo['abis'];
    final buildLabel = (abi != null && abi.isNotEmpty)
        ? 'v${d.appVersion} · $abi'
        : 'v${d.appVersion}';
    final maxH = MediaQuery.of(context).size.height * 0.88;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 368, maxHeight: maxH),
        child: LiquidGlass(
          borderRadius: 32,
          enableBlur: false,
          shadow: false,
          blur: 14,
          tint: const Color(0xD41D1B1C),
          tintBottom: const Color(0xF70A100E),
          rimColor: const Color(0x5CE8E8E8),
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Refined Apple iOS 26 Liquid Glass concentric alert emblem
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 82,
                      height: 82,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFFFF453A).withValues(alpha: 0.24),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(
                      width: 58,
                      height: 58,
                      child: CustomPaint(painter: _ErrorBadgePainter()),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Apple iOS 26 Liquid Glass source capsule pill
                LiquidGlass(
                  borderRadius: 99,
                  blur: 18,
                  shadow: false,
                  tint: const Color(0x28FF6168),
                  tintBottom: const Color(0x14A62F38),
                  rimColor: const Color(0x66FF9DA2),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: FlozColors.coral,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: FlozColors.coral.withValues(alpha: 0.78),
                              blurRadius: 7,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        d.sourceLabel,
                        style: const TextStyle(
                          fontSize: 10.4,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.65,
                          color: Color(0xFFFFCFD2),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 11),

                const Text(
                  'Что-то пошло не так',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 21.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.35,
                    color: FlozColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Отправьте отчёт разработчику — это поможет быстрее поправить сбой',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.6,
                    color: FlozColors.secondary,
                    height: 1.32,
                  ),
                ),
                const SizedBox(height: 15),

                // Error summary + expandable stack trace
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(13, 12, 13, 10),
                  decoration: BoxDecoration(
                    color: const Color(0x14FFFFFF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x22FF8A90), width: 0.8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.title,
                        style: const TextStyle(
                          fontSize: 13.8,
                          fontWeight: FontWeight.w600,
                          color: FlozColors.ink,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        d.message,
                        maxLines: _showDetails ? 10 : 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.2,
                          height: 1.36,
                          color: Color(0xFFD6DCDA),
                        ),
                      ),
                      if (d.stackTrace.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Divider(color: Color(0x16FFFFFF)),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _showDetails = !_showDetails),
                          child: Padding(
                            padding: const EdgeInsets.only(top: 7, bottom: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.terminal_rounded,
                                  size: 14,
                                  color: FlozColors.secondary,
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Технические детали',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: FlozColors.secondary,
                                    ),
                                  ),
                                ),
                                AnimatedRotation(
                                  turns: _showDetails ? 0.5 : 0.0,
                                  duration: const Duration(milliseconds: 220),
                                  child: const Icon(
                                    Icons.expand_more_rounded,
                                    size: 18,
                                    color: FlozColors.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        AnimatedCrossFade(
                          duration: const Duration(milliseconds: 240),
                          crossFadeState: _showDetails
                              ? CrossFadeState.showSecond
                              : CrossFadeState.showFirst,
                          firstChild: const SizedBox.shrink(),
                          secondChild: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 6),
                            padding: const EdgeInsets.all(9),
                            constraints: const BoxConstraints(maxHeight: 118),
                            decoration: BoxDecoration(
                              color: const Color(0x66050807),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: const Color(0x16FFFFFF),
                                width: 0.7,
                              ),
                            ),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                d.stackTrace,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.6,
                                  height: 1.4,
                                  color: Color(0xFFC3CFC9),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 11),

                // Compact Device & App diagnostics grid
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0x12FFFFFF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x1CFFFFFF), width: 0.8),
                  ),
                  child: Column(
                    children: [
                      _DiagRow(label: 'Устройство', value: d.deviceSummary),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Divider(color: Color(0x14FFFFFF)),
                      ),
                      _DiagRow(label: 'Система', value: d.osSummary),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Divider(color: Color(0x14FFFFFF)),
                      ),
                      _DiagRow(label: 'Сборка', value: buildLabel),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Divider(color: Color(0x14FFFFFF)),
                      ),
                      _DiagRow(label: 'Состояние', value: _contextSummary()),
                    ],
                  ),
                ),
                const SizedBox(height: 11),

                // Optional comment input
                TextField(
                  controller: _commentCtrl,
                  maxLines: 2,
                  minLines: 1,
                  style: const TextStyle(fontSize: 13, color: FlozColors.ink),
                  decoration: InputDecoration(
                    hintText: 'Что делали перед сбоем? (необязательно)',
                    hintStyle: const TextStyle(
                      fontSize: 12.6,
                      color: FlozColors.tertiary,
                    ),
                    filled: true,
                    fillColor: const Color(0x14FFFFFF),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0x18FFFFFF)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0x18FFFFFF)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: FlozColors.mint, width: 1.1),
                    ),
                  ),
                ),
                const SizedBox(height: 9),

                // Privacy assurance line
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 13,
                      color: FlozColors.mintMid,
                    ),
                    SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Ссылки, ключи и UUID скрываются автоматически',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.8,
                          color: FlozColors.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Animated primary action / sending / sent / offline confirmation
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutBack,
                  child: _stage == 'sending'
                      ? Container(
                          key: const ValueKey('sending'),
                          width: double.infinity,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: FlozColors.mint.withValues(alpha: 0.14),
                            border: Border.all(
                              color: FlozColors.mint.withValues(alpha: 0.42),
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CupertinoActivityIndicator(
                                radius: 9,
                                color: FlozColors.mintSoft,
                              ),
                              SizedBox(width: 10),
                              Text(
                                'Отправляем отчёт...',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: FlozColors.mintSoft,
                                ),
                              ),
                            ],
                          ),
                        )
                      : _stage == 'sent'
                          ? Container(
                              key: const ValueKey('sent'),
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                color: FlozColors.mint.withValues(alpha: 0.16),
                                border: Border.all(color: FlozColors.mint, width: 1.1),
                              ),
                              child: Column(
                                children: [
                                  const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.check_circle_rounded,
                                        color: FlozColors.mint,
                                        size: 19,
                                      ),
                                      SizedBox(width: 7),
                                      Text(
                                        'Отправлено разработчику',
                                        style: TextStyle(
                                          fontSize: 14.2,
                                          fontWeight: FontWeight.w700,
                                          color: FlozColors.mintSoft,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_reportId != null && _reportId!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        _reportId!,
                                        style: const TextStyle(
                                          fontSize: 10.6,
                                          color: FlozColors.secondary,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            )
                          : _stage == 'offline'
                              ? Container(
                                  key: const ValueKey('offline'),
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    color: FlozColors.amber.withValues(alpha: 0.14),
                                    border: Border.all(
                                      color: FlozColors.amber.withValues(alpha: 0.58),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.cloud_off_rounded,
                                        color: FlozColors.amber,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _resultMsg.isNotEmpty
                                              ? _resultMsg
                                              : 'Сохранено локально — отправится в домашней сети',
                                          style: const TextStyle(
                                            fontSize: 12.2,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFFFFE6B8),
                                            height: 1.28,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : PressScale(
                                  key: const ValueKey('send'),
                                  scale: 0.965,
                                  onTap: _send,
                                  child: SizedBox(
                                    width: double.infinity,
                                    height: 48,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color(0xFF52F9B7),
                                            FlozColors.mint,
                                            Color(0xFF0284C7),
                                          ],
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: FlozColors.mint.withValues(alpha: 0.30),
                                            blurRadius: 16,
                                            offset: const Offset(0, 5),
                                          ),
                                        ],
                                      ),
                                      child: const Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.send_rounded,
                                            size: 17,
                                            color: Color(0xFF051810),
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'Отправить отчёт',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF051810),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                ),
                const SizedBox(height: 8),

                // Secondary actions: Копировать + Закрыть
                Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _copyReport,
                        icon: const Icon(
                          Icons.copy_rounded,
                          size: 15,
                          color: FlozColors.mintMid,
                        ),
                        label: const Text(
                          'Копировать',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: FlozColors.mintSoft,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          _stage == 'sent' || _stage == 'offline' ? 'Готово' : 'Закрыть',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: FlozColors.secondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DiagRow extends StatelessWidget {
  const _DiagRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: FlozColors.secondary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.2,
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

/// Refined Apple iOS 26 Liquid Glass alert emblem: frosted translucent ruby
/// glass sphere with directional specular rim and crisp SF-style exclamation mark.
class _ErrorBadgePainter extends CustomPainter {
  const _ErrorBadgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.5);
    final outerRect = Offset.zero & size;
    final outerR = w * 0.46;

    // 1. Soft translucent glass orb base (Apple System Red at calm dark-mode depth)
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.30, -0.36),
          radius: 1.05,
          colors: [
            Color(0x66FF746B),
            Color(0x40FF453A),
            Color(0x2B7A181D),
          ],
          stops: [0.0, 0.55, 1.0],
        ).createShader(outerRect),
    );

    // 2. Hairline optical specular rim around the glass sphere
    canvas.drawCircle(
      center,
      outerR - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xB8FFFFFF),
            Color(0x38FF9D97),
            Color(0x18FFFFFF),
            Color(0x52FF6961),
          ],
          stops: [0.0, 0.35, 0.72, 1.0],
        ).createShader(outerRect),
    );

    // 3. Inner elevated satin-coral disk (concentric SF Symbol depth)
    final innerR = w * 0.33;
    final innerRect = Rect.fromCircle(center: center, radius: innerR);
    canvas.drawCircle(
      center,
      innerR + 2.5,
      Paint()
        ..color = const Color(0x33FF453A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(
      center,
      innerR,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFF6961), Color(0xFFD9382E)],
        ).createShader(innerRect),
    );
    canvas.drawCircle(
      center,
      innerR - 0.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x88FFFFFF), Color(0x00FFFFFF)],
        ).createShader(innerRect),
    );

    // 4. Crisp SF-proportioned rounded exclamation mark
    final barPaint = Paint()
      ..color = Colors.white
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.088
      ..isAntiAlias = true;
    canvas.drawLine(
      Offset(w * 0.50, h * 0.335),
      Offset(w * 0.50, h * 0.525),
      barPaint,
    );
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.655),
      w * 0.048,
      Paint()
        ..color = Colors.white
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _ErrorBadgePainter old) => false;
}
