import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../models/floz_models.dart';
import '../../services/error_reporter.dart';
import '../../services/windows_system_proxy.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../widgets/about_sheet.dart';
import '../widgets/nori_crypto_sheet.dart';
import 'desktop_chrome.dart';
import 'desktop_dialogs.dart';

class DesktopSettingsView extends StatefulWidget {
  const DesktopSettingsView({super.key, required this.ctrl});

  final FlozController ctrl;

  @override
  State<DesktopSettingsView> createState() => _DesktopSettingsViewState();
}

class _DesktopSettingsViewState extends State<DesktopSettingsView> {
  bool _autoStart = false;

  @override
  void initState() {
    super.initState();
    WindowsSystemProxy.isAutoStartEnabled().then((v) {
      if (mounted) setState(() => _autoStart = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    final isAdmin = ctrl.isWindowsAdmin;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left Column: Windows & System + Privacy
          Expanded(
            child: Column(
              children: [
                DesktopGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Windows и система',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: FlozColors.ink,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _toggle(
                        'Системный прокси Windows',
                        'Мгновенно проксирует браузеры и Telegram без UAC',
                        s.systemProxyEnabled,
                        (v) => ctrl.setDesktopSystemProxy(v),
                      ),
                      const Divider(height: 20),
                      _toggle(
                        'Режим TUN (WinTUN)',
                        isAdmin
                            ? 'Захватывает весь системный трафик и игры'
                            : 'Требуется запуск Nori от имени администратора',
                        s.desktopTunEnabled,
                        (v) async {
                          final r = await ctrl.setDesktopTunMode(v);
                          if (r == 'needs_admin' && context.mounted) {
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
                      if (!isAdmin) ...[
                        const SizedBox(height: 10),
                        DesktopPillButton(
                          icon: Icons.admin_panel_settings_rounded,
                          label: 'Перезапустить от администратора (для TUN)',
                          active: true,
                          onTap: () => WindowsSystemProxy.relaunchAsAdmin(),
                        ),
                      ],
                      const Divider(height: 20),
                      _toggle(
                        'Сворачивать в трей при закрытии',
                        'Кнопка «×» скрывает окно, сохраняя активный VPN',
                        s.minimizeToTray,
                        (v) => ctrl.updateSettings((st) => st.minimizeToTray = v),
                      ),
                      const Divider(height: 20),
                      _toggle(
                        'Запускать вместе с Windows',
                        'Тихий старт в системном трее при входе в систему',
                        _autoStart,
                        (v) async {
                          final ok = await WindowsSystemProxy.setAutoStart(v);
                          if (ok && mounted) setState(() => _autoStart = v);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                DesktopGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Приватность и ссылки',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: FlozColors.ink,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _toggle(
                        'Отправлять HWID при обновлении подписок',
                        'Нужно для панелей Remnawave / Marzban',
                        s.sendHwid,
                        (v) => ctrl.updateSettings((st) => st.sendHwid = v),
                      ),
                      const Divider(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: DesktopPillButton(
                              icon: Icons.lock_rounded,
                              label: 'Шифратор ссылок',
                              active: true,
                              onTap: () => showNoriEncryptSheet(context),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DesktopPillButton(
                              icon: Icons.info_outline_rounded,
                              label: 'О Nori ${FlozAppInfo.version}',
                              onTap: () => showFlozAboutSheet(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 18),

          // Right Column: Mihomo Core & Network
          Expanded(
            child: DesktopGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ядро Mihomo (Clash Meta)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: FlozColors.ink,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _infoRow(
                    'Состояние',
                    ctrl.mihomo.isRunning
                        ? 'Работает (${ctrl.mihomo.coreVersion})'
                        : 'Остановлено',
                    accent: ctrl.mihomo.isRunning ? FlozColors.mint : FlozColors.secondary,
                  ),
                  const Divider(height: 20),
                  _infoRow('Смешанный порт (HTTP + SOCKS5)', '127.0.0.1:${s.httpPort}'),
                  const Divider(height: 20),
                  _infoRow('DNS-сервер', s.dohEnabled ? 'DoH · ${s.dnsServer}' : s.dnsServer),
                  const Divider(height: 20),
                  _toggle(
                    'DoH (DNS поверх HTTPS)',
                    'Шифрует DNS-запросы внутри Mihomo Fake-IP',
                    s.dohEnabled,
                    (v) => ctrl.updateSettings((st) => st.dohEnabled = v),
                  ),
                  const Divider(height: 20),
                  _toggle(
                    'Автообновление подписок',
                    'Тихо обновляет профиль по расписанию провайдера',
                    s.autoUpdateSubs,
                    (v) => ctrl.updateSettings((st) => st.autoUpdateSubs = v),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DesktopPillButton(
                          icon: Icons.folder_open_rounded,
                          label: 'Папка конфига',
                          onTap: () => ctrl.mihomo.openConfigFolder(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DesktopPillButton(
                          icon: Icons.restart_alt_rounded,
                          label: 'Перезапуск ядра',
                          onTap: () {
                            if (ctrl.status == TunnelStatus.connected) {
                              ctrl.toggleConnect();
                              Future<void>.delayed(
                                const Duration(milliseconds: 350),
                                ctrl.toggleConnect,
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toggle(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.2,
                  fontWeight: FontWeight.w600,
                  color: FlozColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11.6, color: FlozColors.secondary),
              ),
            ],
          ),
        ),
        Transform.scale(
          scale: 0.84,
          child: CupertinoSwitch(
            value: value,
            activeTrackColor: FlozColors.mint,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value, {Color? accent}) {
    return Row(
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: FlozColors.secondary)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: accent ?? FlozColors.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
