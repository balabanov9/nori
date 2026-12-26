import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../models/floz_models.dart';
import '../../services/windows_system_proxy.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../widgets/connect_orb.dart';
import '../widgets/ios_group.dart';
import 'desktop_chrome.dart';
import 'desktop_dialogs.dart';

class DesktopHomeView extends StatelessWidget {
  const DesktopHomeView({
    super.key,
    required this.ctrl,
    required this.onOpenLocations,
    required this.onOpenImport,
  });

  final FlozController ctrl;
  final VoidCallback onOpenLocations;
  final VoidCallback onOpenImport;

  @override
  Widget build(BuildContext context) {
    final node = ctrl.activeServer;
    final sub = ctrl.primarySub;
    final connected = ctrl.status == TunnelStatus.connected;
    final connecting = ctrl.status == TunnelStatus.connecting;
    final direct = connected && ctrl.routingMode == RoutingMode.direct;
    final localOnly = connected && !ctrl.desktopTunActive && !ctrl.settings.systemProxyEnabled;
    final statusColor = direct || localOnly || connecting
        ? FlozColors.amber
        : connected ? FlozColors.mint : FlozColors.tertiary;
    final statusLabel = switch (ctrl.status) {
      TunnelStatus.disconnected => 'Отключено',
      TunnelStatus.connecting => 'Подключение…',
      TunnelStatus.connected when direct => 'Напрямую · без прокси',
      TunnelStatus.connected when localOnly => 'Локальный порт ${ctrl.settings.httpPort}',
      TunnelStatus.connected when ctrl.desktopTunActive => 'Подключено · TUN',
      TunnelStatus.connected => 'Системный прокси',
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // LEFT HERO COLUMN: Signature Liquid Glass Connect Orb & Active Server
          SizedBox(
            width: 318,
            child: DesktopGlassCard(
              highlighted: connected,
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Connection status pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      color: connected
                          ? statusColor.withValues(alpha: 0.16)
                          : const Color(0x14FFFFFF),
                      border: Border.all(
                        color: connected
                            ? statusColor.withValues(alpha: 0.45)
                            : const Color(0x22FFFFFF),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: statusColor,
                            boxShadow: connected
                                ? [
                                    BoxShadow(
                                      color: statusColor.withValues(alpha: 0.8),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: connected || connecting ? statusColor : FlozColors.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Signature Nori Liquid Glass Connect Orb
                  SizedBox(
                    height: 214,
                    child: Center(
                      child: ConnectOrb(
                        status: ctrl.status,
                        onTap: node == null ? onOpenImport : ctrl.toggleConnect,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Session timer (zero full-app rebuilds!)
                  ValueListenableBuilder<Duration>(
                    valueListenable: ctrl.sessionDurationNotifier,
                    builder: (_, d, _) => Text(
                      connected ? FlozController.formatDuration(d)
                          : connecting ? 'Нажмите для отмены'
                          : node == null ? 'Добавить профиль' : 'Нажмите для запуска',
                      style: TextStyle(
                        fontSize: connected ? 22 : 14,
                        fontWeight: connected ? FontWeight.w600 : FontWeight.w500,
                        letterSpacing: connected ? 1.2 : 0,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: connected ? FlozColors.ink : FlozColors.secondary,
                      ),
                    ),
                  ),

                  if (ctrl.lastVpnError != null && ctrl.lastVpnError!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                      decoration: BoxDecoration(
                        color: FlozColors.coral.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: FlozColors.coral.withValues(alpha: 0.35),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        ctrl.lastVpnError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.8,
                          color: Color(0xFFFFD1D9),
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  const Divider(color: Color(0x18FFFFFF)),
                  const SizedBox(height: 14),

                  // Active Server selector tile
                  if (node != null)
                    Tooltip(
                      message: node.displayName,
                      child: InkWell(
                        onTap: onOpenLocations,
                        borderRadius: BorderRadius.circular(15),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(15),
                            color: const Color(0x12FFFFFF),
                            border: Border.all(color: const Color(0x1EFFFFFF), width: 0.8),
                          ),
                          child: Row(
                            children: [
                              CountrySquircle(code: node.country, size: 38),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      node.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: FlozColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        ProtocolTag(protocol: node.protocol),
                                        if (ctrl.settings.autoPickFastest) ...[
                                          const SizedBox(width: 6),
                                          const Text(
                                            '✦ Авто',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: FlozColors.mintMid,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              LatencyLabel(pingMs: node.pingMs),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: FlozColors.tertiary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: onOpenImport,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Добавить подписку'),
                      ),
                    ),

                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DesktopPillButton(
                          icon: Icons.auto_awesome_rounded,
                          label: 'Автовыбор',
                          active: ctrl.settings.autoPickFastest,
                          onTap: () {
                            if (ctrl.settings.autoPickFastest) {
                              ctrl.updateSettings((s) => s.autoPickFastest = false);
                            } else {
                              ctrl.enableAutoPickAndSelect();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DesktopPillButton(
                          icon: Icons.speed_rounded,
                          label: ctrl.isPingingAll ? 'Пинг…' : 'Пинг всех',
                          active: ctrl.isPingingAll,
                          onTap: () => ctrl.isPingingAll ? ctrl.cancelPingAll() : ctrl.pingAll(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 20),

          // RIGHT BENTO COLUMN: Traffic Sparkline + Subscription & Windows Mode Cards
          Expanded(
            child: Column(
              children: [
                // 1. Live Mihomo Speed Sparkline Card
                DesktopGlassCard(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Сетевой поток',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: FlozColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          ValueListenableBuilder<(int down, int up)>(
                            valueListenable: ctrl.liveSpeedNotifier,
                            builder: (_, sp, _) => Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _speedBadge('↓', formatSpeedBps(sp.$1), FlozColors.mint),
                                const SizedBox(width: 10),
                                _speedBadge('↑', formatSpeedBps(sp.$2), const Color(0xFF93C5FD)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ValueListenableBuilder<List<(int down, int up)>>(
                        valueListenable: ctrl.trafficHistoryNotifier,
                        builder: (_, hist, _) => DesktopSpeedChart(
                          history: hist,
                          height: 126,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        runSpacing: 4,
                        spacing: 12,
                        children: [
                          ValueListenableBuilder<List<(int, int)>>(
                            valueListenable: ctrl.trafficHistoryNotifier,
                            builder: (_, history, child) => Text(
                            'За сессию: ↓ ${formatTrafficBytes(ctrl.sessionDownBytes)} · ↑ ${formatTrafficBytes(ctrl.sessionUpBytes)}',
                            style: const TextStyle(
                              fontSize: 11.8,
                              color: FlozColors.secondary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          ),
                          Text(
                            ctrl.mihomo.coreVersion.isNotEmpty
                                ? 'Mihomo ${ctrl.mihomo.coreVersion}'
                                : 'Ядро Mihomo · смешанный порт ${ctrl.settings.httpPort}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: FlozColors.tertiary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // 2. Bottom 2-column Bento row: Subscription + Windows Mode
                LayoutBuilder(builder: (context, bounds) {
                  final subscription = _buildSubscriptionCard(context, sub);
                  final modes = _buildWindowsModeCard(context);
                  if (bounds.maxWidth < 500) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [subscription, const SizedBox(height: 16), modes],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: subscription),
                        const SizedBox(width: 18),
                        Expanded(child: modes),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _speedBadge(String arrow, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: color.withValues(alpha: 0.13),
        border: Border.all(color: color.withValues(alpha: 0.32), width: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            arrow,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: FlozColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionCard(BuildContext context, SubscriptionInfo? sub) {
    if (sub == null) {
      return DesktopGlassCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Подписка',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: FlozColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Импортируйте ссылку подписки, Clash YAML, vless:// или защищённую ссылку nori://crypt2/.',
              style: TextStyle(fontSize: 12.4, color: FlozColors.secondary, height: 1.4),
            ),
            const SizedBox(height: 14),
            DesktopPillButton(
              icon: Icons.add_link_rounded,
              label: 'Импортировать профиль',
              active: true,
              onTap: onOpenImport,
            ),
          ],
        ),
      );
    }

    final ratio = sub.usageRatio;
    final exp = sub.expireAt;
    final expText = exp != null
        ? 'до ${exp.day.toString().padLeft(2, '0')}.${exp.month.toString().padLeft(2, '0')}.${exp.year}'
        : 'Без срока';

    return DesktopGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sub.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.8,
                    fontWeight: FontWeight.w600,
                    color: FlozColors.ink,
                  ),
                ),
              ),
              if (ctrl.subscriptions.length > 1)
                InkWell(
                  onTap: () {
                    final nextIdx = (ctrl.primarySubIndex + 1) % ctrl.subscriptions.length;
                    ctrl.selectSubscription(ctrl.subscriptions[nextIdx].id);
                  },
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0x18FFFFFF),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '${ctrl.primarySubIndex + 1}/${ctrl.subscriptions.length}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: FlozColors.mintSoft,
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: ctrl.isImporting ? null : () => ctrl.refreshSubscription(sub),
                icon: Icon(
                  Icons.refresh_rounded,
                  size: 17,
                  color: ctrl.isImporting ? FlozColors.tertiary : FlozColors.mint,
                ),
                tooltip: 'Обновить подписку',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  sub.totalBytes > 0
                      ? '${SubscriptionInfo.formatBytes(sub.usedBytes)} / ${SubscriptionInfo.formatBytes(sub.totalBytes)}'
                      : '${ctrl.visibleServers.length} локаций',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    color: FlozColors.mintSoft,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                expText,
                style: const TextStyle(fontSize: 11.4, color: FlozColors.secondary),
              ),
            ],
          ),
          if (sub.totalBytes > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                backgroundColor: const Color(0x18FFFFFF),
                valueColor: const AlwaysStoppedAnimation(FlozColors.mint),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            sub.announce.isNotEmpty
                ? sub.announce
                : ctrl.settings.autoUpdateSubs
                    ? 'Автообновление раз в ${sub.updateIntervalHours.clamp(1, 168)} ч'
                    : 'Автообновление выключено',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.8, color: FlozColors.secondary, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _buildWindowsModeCard(BuildContext context) {
    final isAdmin = ctrl.isWindowsAdmin;
    return DesktopGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Windows',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.8,
                    fontWeight: FontWeight.w600,
                    color: FlozColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  color: isAdmin
                      ? FlozColors.mint.withValues(alpha: 0.16)
                      : const Color(0x14FFFFFF),
                ),
                child: Text(
                  isAdmin ? 'Админ' : 'Без UAC',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: isAdmin ? FlozColors.mintSoft : FlozColors.secondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _switchRow(
            title: 'Системный прокси',
            subtitle: 'Для приложений с прокси Windows',
            value: ctrl.settings.systemProxyEnabled,
            onChanged: (v) => ctrl.setDesktopSystemProxy(v),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(color: Color(0x16FFFFFF)),
          ),
          _switchRow(
            title: 'Режим TUN (WinTUN)',
            subtitle: isAdmin
                ? 'Весь трафик игр и приложений'
                : 'Нужен запуск от администратора',
            value: ctrl.settings.desktopTunEnabled,
            onChanged: (v) async {
              final res = await ctrl.setDesktopTunMode(v);
              if (res == 'needs_admin' && context.mounted) {
                final ok = await showMacConfirmDialog(
                  context,
                  icon: Icons.admin_panel_settings_rounded,
                  title: 'Нужны права администратора',
                  message: 'Режим TUN (WinTUN) создаёт виртуальный сетевой адаптер Windows. Перезапустить Nori с правами администратора?',
                  confirmLabel: 'Перезапустить',
                );
                if (ok) await WindowsSystemProxy.relaunchAsAdmin();
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _switchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: FlozColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11.4, color: FlozColors.secondary),
              ),
            ],
          ),
        ),
        Transform.scale(
          scale: 0.82,
          child: CupertinoSwitch(
            value: value,
            activeTrackColor: FlozColors.mint,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
