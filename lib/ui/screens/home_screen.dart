import 'package:flutter/material.dart';

import '../../models/floz_models.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../widgets/connect_orb.dart';
import '../widgets/empty_home_view.dart';
import '../widgets/floz_logo.dart';
import '../widgets/ios_group.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/press_scale.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.ctrl,
    required this.onOpenLocations,
    required this.onOpenChecks,
    required this.onOpenImport,
  });

  final FlozController ctrl;
  final VoidCallback onOpenLocations;
  final VoidCallback onOpenChecks;
  final VoidCallback onOpenImport;

  Color _dotColor(String id) {
    final r = ctrl.serviceResults.firstWhere(
      (e) => e.target.id == id,
      orElse: () => ctrl.serviceResults.first,
    );
    switch (r.state) {
      case ProbeState.ok:
        return FlozColors.mint;
      case ProbeState.slow:
        return FlozColors.amber;
      case ProbeState.blocked:
        return FlozColors.coral;
      case ProbeState.checking:
        return FlozColors.mintSoft;
      case ProbeState.idle:
        return FlozColors.tertiary;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ctrl.servers.isEmpty) {
      return EmptyHomeView(onOpenImport: onOpenImport);
    }

    final node = ctrl.activeServer;
    final sub = ctrl.primarySub;
    final isOn = ctrl.status == TunnelStatus.connected;
    final isBusy = ctrl.status == TunnelStatus.connecting;

    final statusText = isOn
        ? (ctrl.xrayStatus.isReady || (node != null && !node.isDemo)
            ? 'Защита включена'
            : 'Подключено · демо-режим')
        : isBusy
            ? 'Подключаемся...'
            : 'Не подключено';
    final statusColor = isOn
        ? FlozColors.mint
        : isBusy
            ? FlozColors.mintSoft
            : FlozColors.secondary;

    final modeIndex = RoutingMode.values.indexOf(ctrl.routingMode);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 102),
        child: Column(
          children: [
            Row(
              children: [
                const FlozWordmark(fontSize: 21),
                const Spacer(),
                PressScale(
                  scale: 0.90,
                  onTap: onOpenImport,
                  child: const LiquidGlass(
                    borderRadius: 14,
                    blur: 18,
                    tint: Color(0x22FFFFFF),
                    tintBottom: Color(0x0DFFFFFF),
                    rimColor: Color(0x48FFFFFF),
                    shadow: false,
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.add_rounded,
                      size: 21,
                      color: FlozColors.mintSoft,
                    ),
                  ),
                ),
              ],
            ),

            if (sub != null) ...[
              const SizedBox(height: 14),
              LiquidGlass(
                borderRadius: 18,
                blur: 20,
                tint: const Color(0x1E25352E),
                tintBottom: const Color(0x10131C18),
                rimColor: const Color(0x38FFFFFF),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            sub.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (sub.totalBytes > 0)
                          Text(
                            sub.usedBytes >= sub.totalBytes
                                ? 'Лимит исчерпан'
                                : '${SubscriptionInfo.formatBytes(sub.usedBytes)} / ${SubscriptionInfo.formatBytes(sub.totalBytes)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: sub.usedBytes >= sub.totalBytes
                                  ? FlozColors.coral
                                  : FlozColors.secondary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: FlozColors.mintTint,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: FlozColors.mint.withValues(alpha: 0.32),
                              ),
                            ),
                            child: const Text(
                              'Безлимит',
                              style: TextStyle(
                                fontSize: 10.8,
                                fontWeight: FontWeight.w600,
                                color: FlozColors.mintSoft,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (sub.totalBytes > 0) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: sub.usageRatio),
                          duration: const Duration(milliseconds: 520),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, __) => LinearProgressIndicator(
                            value: v,
                            minHeight: 4.5,
                            backgroundColor: const Color(0x1AFFFFFF),
                            color: sub.usageRatio >= 0.95
                                ? FlozColors.coral
                                : sub.usageRatio >= 0.80
                                    ? FlozColors.amber
                                    : FlozColors.mint,
                          ),
                        ),
                      ),
                    ] else if (sub.usedBytes > 0 || sub.expireAt != null) ...[
                      const SizedBox(height: 5),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            sub.usedBytes > 0
                                ? 'Потрачено ${SubscriptionInfo.formatBytes(sub.usedBytes)}'
                                : 'Трафик без ограничений',
                            style: const TextStyle(
                              fontSize: 11.2,
                              color: FlozColors.tertiary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (sub.expireAt != null)
                            Text(
                              'до ${sub.expireAt!.day.toString().padLeft(2, '0')}.${sub.expireAt!.month.toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                fontSize: 11.2,
                                color: FlozColors.mintSoft,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],

            const Spacer(flex: 2),

            LiquidGlass(
              borderRadius: 99,
              blur: 16,
              shadow: false,
              tint: statusColor.withValues(alpha: 0.16),
              tintBottom: statusColor.withValues(alpha: 0.08),
              rimColor: statusColor.withValues(alpha: 0.40),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Row(
                  key: ValueKey(statusText),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                        boxShadow: isOn
                            ? [
                                BoxShadow(
                                  color: statusColor.withValues(alpha: 0.7),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 260),
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 34,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: isOn ? FlozColors.ink : const Color(0xFF7B8580),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: ValueListenableBuilder<Duration>(
                valueListenable: ctrl.sessionDurationNotifier,
                builder: (_, d, __) => Text(
                  FlozController.formatDuration(
                    d == Duration.zero ? ctrl.sessionDuration : d,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),

            ConnectOrb(
              status: ctrl.status,
              onTap: ctrl.toggleConnect,
            ),
            const SizedBox(height: 2),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                ctrl.lastVpnError != null
                    ? 'Не удалось подключиться — проверьте детали'
                    : isOn
                        ? 'Нажмите, чтобы отключить'
                        : isBusy
                            ? 'Подбираем быстрый маршрут...'
                            : (ctrl.settings.autoPickFastest
                                ? 'Быстрое подключение к лучшему серверу'
                                : 'Нажмите, чтобы включить защиту'),
                key: ValueKey('${isOn}_${isBusy}_${ctrl.lastVpnError != null}'),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.2,
                  color: ctrl.lastVpnError != null
                      ? FlozColors.amber
                      : FlozColors.secondary,
                ),
              ),
            ),

            const Spacer(flex: 2),

            PressScale(
              onTap: onOpenChecks,
              child: LiquidGlass(
                borderRadius: 16,
                blur: 20,
                tint: const Color(0x1D23322B),
                tintBottom: const Color(0x10111916),
                rimColor: const Color(0x36FFFFFF),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                child: Row(
                  children: [
                    _QuickChip(label: 'YouTube', color: _dotColor('youtube')),
                    const SizedBox(width: 9),
                    _QuickChip(label: 'TG', color: _dotColor('telegram')),
                    const SizedBox(width: 9),
                    _QuickChip(label: 'Discord', color: _dotColor('discord')),
                    const SizedBox(width: 9),
                    _QuickChip(label: 'GPT', color: _dotColor('chatgpt')),
                    const Spacer(),
                    const Text(
                      'Тест',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: FlozColors.mintSoft,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: FlozColors.mintSoft,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            PressScale(
              onTap: onOpenLocations,
              child: LiquidGlass(
                borderRadius: 20,
                blur: 22,
                emeraldGlow: isOn,
                tint: isOn
                    ? const Color(0x24152840)
                    : const Color(0x1E23312B),
                tintBottom: const Color(0x12101815),
                rimColor: isOn
                    ? FlozColors.mintSoft.withValues(alpha: 0.44)
                    : const Color(0x38FFFFFF),
                padding: const EdgeInsets.all(12),
                child: node == null
                    ? const Row(
                        children: [
                          SquircleIcon(
                            icon: Icons.public_rounded,
                            color: Color(0xFF162436),
                            iconColor: FlozColors.mint,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text('Добавьте свою подписку FlozVPN'),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: FlozColors.tertiary),
                        ],
                      )
                    : Row(
                        children: [
                          CountrySquircle(code: node.country, size: 42),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              node.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          LatencyLabel(pingMs: node.pingMs),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: FlozColors.tertiary,
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 10),

            // Gliding Liquid Glass segmented control
            LiquidGlass(
              borderRadius: 16,
              blur: 18,
              shadow: false,
              tint: const Color(0x1C202D27),
              tintBottom: const Color(0x100E1512),
              rimColor: const Color(0x32FFFFFF),
              padding: const EdgeInsets.all(4),
              child: SizedBox(
                height: 36,
                child: Stack(
                  children: [
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutBack,
                      alignment: Alignment(-1.0 + modeIndex.toDouble(), 0),
                      child: FractionallySizedBox(
                        widthFactor: 1 / RoutingMode.values.length,
                        heightFactor: 1.0,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0x34FFFFFF), Color(0x1A38BDF8)],
                            ),
                            border: Border.all(
                              color: const Color(0x42FFFFFF),
                              width: 0.8,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: RoutingMode.values.map((m) {
                        final active = ctrl.routingMode == m;
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => ctrl.setRoutingMode(m),
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 180),
                                style: TextStyle(
                                  fontFamily: 'Roboto',
                                  fontSize: 12.8,
                                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                  color: active ? FlozColors.mintSoft : FlozColors.secondary,
                                ),
                                child: Text(m.label),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          width: 6.5,
          height: 6.5,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: FlozColors.ink,
          ),
        ),
      ],
    );
  }
}
