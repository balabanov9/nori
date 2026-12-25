import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../models/floz_models.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../widgets/ios_group.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/press_scale.dart';
import '../widgets/service_icons.dart';

class ChecksScreen extends StatelessWidget {
  const ChecksScreen({super.key, required this.ctrl});

  final FlozController ctrl;

  Color _stateColor(ProbeState state) {
    switch (state) {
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

  String _stateText(ServiceCheckResult r) {
    switch (r.state) {
      case ProbeState.ok:
        return r.latencyMs != null ? '${r.latencyMs} мс' : 'ОК';
      case ProbeState.slow:
        return r.latencyMs != null ? '${r.latencyMs} мс' : 'Медл.';
      case ProbeState.blocked:
        return 'Нет доступа';
      case ProbeState.checking:
        return '...';
      case ProbeState.idle:
        return '—';
    }
  }

  String _humanDetail(ServiceCheckResult r) {
    if (r.isDemo) {
      if (r.target.expectDirect) return 'Работает напрямую · пример';
      if (r.state == ProbeState.slow) return 'Открывается медленно · пример';
      return 'Открывается быстро · пример';
    }
    switch (r.target.id) {
      case 'youtube':
        return r.state == ProbeState.idle ? 'Видео и стримы' : r.detail;
      case 'telegram':
        return r.state == ProbeState.idle ? 'Звонки и сообщения' : r.detail;
      case 'instagram':
        return r.state == ProbeState.idle ? 'Лента и сторис' : r.detail;
      case 'discord':
        return r.state == ProbeState.idle ? 'Голос и чаты' : r.detail;
      case 'chatgpt':
        return r.state == ProbeState.idle ? 'Нейросеть и работа' : r.detail;
      case 'google':
        return r.state == ProbeState.idle ? 'Поиск и сервисы' : r.detail;
      case 'x':
        return r.state == ProbeState.idle ? 'Лента и новости' : r.detail;
      case 'yandex':
        return r.state == ProbeState.idle ? 'Напрямую без VPN' : r.detail;
      default:
        return r.detail;
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = ctrl.serviceResults;
    final okCount = results.where((r) => r.state == ProbeState.ok).length;
    final slowCount = results.where((r) => r.state == ProbeState.slow).length;
    final blockedCount = results.where((r) => r.state == ProbeState.blocked).length;
    final testedCount = okCount + slowCount + blockedCount;

    final String heroTitle;
    final Color heroColor;
    final IconData heroIcon;
    if (ctrl.isCheckingServices) {
      heroTitle = 'Проверяем сервисы...';
      heroColor = FlozColors.mintSoft;
      heroIcon = Icons.network_check_rounded;
    } else if (testedCount == 0) {
      heroTitle = 'Готово к проверке';
      heroColor = FlozColors.secondary;
      heroIcon = Icons.health_and_safety_outlined;
    } else if (blockedCount == 0 && slowCount == 0) {
      heroTitle = ctrl.checksArePreviewSample
          ? 'Пример: все сервисы доступны'
          : 'Всё работает отлично ($okCount/${results.length})';
      heroColor = FlozColors.mint;
      heroIcon = Icons.verified_user_rounded;
    } else if (blockedCount == 0) {
      heroTitle = ctrl.checksArePreviewSample
          ? 'Пример: $okCount быстро · $slowCount медленно'
          : '$okCount быстро · $slowCount медленно';
      heroColor = FlozColors.mint;
      heroIcon = Icons.speed_rounded;
    } else {
      heroTitle = 'Доступно $okCount · недоступно $blockedCount';
      heroColor = FlozColors.coral;
      heroIcon = Icons.gpp_maybe_rounded;
    }

    final routeBadge = ctrl.checksArePreviewSample
        ? 'Пример интерфейса · подключите подписку'
        : ctrl.xrayStatus.packetTunnel
            ? 'Туннель iOS · по правилам маршрутизации'
        : ctrl.xrayStatus.httpUp
            ? 'Проверка идёт через защищённый туннель'
            : 'Обычная сеть (без VPN)';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 108),
        children: [
          Row(
            children: [
              const Text(
                'Проверка',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              const Spacer(),
              if (ctrl.exitIp != null)
                LiquidGlass(
                  borderRadius: 99,
                  blur: 14,
                  shadow: false,
                  tint: const Color(0x1E152236),
                  tintBottom: const Color(0x120A1220),
                  rimColor: const Color(0x2FFFFFFF),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  child: Text(
                    ctrl.checksArePreviewSample
                        ? 'Нидерланды · пример'
                        : 'IP: ${ctrl.exitIp}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: FlozColors.mintSoft,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          LiquidGlass(
            borderRadius: 22,
            blur: 22,
            emeraldGlow: blockedCount == 0 && testedCount > 0,
            tint: const Color(0x28183328),
            tintBottom: const Color(0x160E1A15),
            rimColor: heroColor.withValues(alpha: 0.42),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: heroColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(heroIcon, color: heroColor, size: 23),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            heroTitle,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            routeBadge,
                            style: const TextStyle(
                              fontSize: 12,
                              color: FlozColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                PressScale(
                  scale: 0.97,
                  onTap: ctrl.isCheckingServices ? null : ctrl.checkAllServices,
                  child: SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: FilledButton.icon(
                      onPressed: ctrl.isCheckingServices ? null : ctrl.checkAllServices,
                      icon: ctrl.isCheckingServices
                          ? const CupertinoActivityIndicator(
                              radius: 8,
                              color: Color(0xFF07160F),
                            )
                          : const Icon(Icons.network_check_rounded, size: 19),
                      label: Text(
                        ctrl.isCheckingServices
                            ? 'Проверяем скорость...'
                            : 'Проверить сервисы',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          IosGroup(
            header: 'Популярные сервисы',
            footer:
                'Проверяем, открываются ли нужные приложения и сайты. Российские сервисы проверяются напрямую. Нажмите на любой пункт для повторного теста.',
            children: [
              for (var i = 0; i < results.length; i++) ...[
                if (i > 0) const Divider(indent: 60),
                _ServiceRow(
                  result: results[i],
                  subtitle: _humanDetail(results[i]),
                  stateColor: _stateColor(results[i].state),
                  stateLabel: _stateText(results[i]),
                  onTap: () => ctrl.checkSingleService(results[i].target.id),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.result,
    required this.subtitle,
    required this.stateColor,
    required this.stateLabel,
    required this.onTap,
  });

  final ServiceCheckResult result;
  final String subtitle;
  final Color stateColor;
  final String stateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final checking = result.state == ProbeState.checking;
    return PressScale(
      scale: 0.985,
      onTap: checking ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9.2),
        child: Row(
          children: [
            ServiceBrandIcon(id: result.target.id, size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.target.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: FlozColors.secondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: checking
                  ? const SizedBox(
                      key: ValueKey('chk'),
                      width: 60,
                      child: Center(child: CupertinoActivityIndicator(radius: 8)),
                    )
                  : Container(
                      key: ValueKey('${result.state}_$stateLabel'),
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: stateColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: stateColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            stateLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: stateColor,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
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
