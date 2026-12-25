import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../../models/floz_models.dart';
import '../../services/mihomo_models.dart';
import '../../services/nori_crypto_link.dart';
import '../../services/windows_system_proxy.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../screens/checks_screen.dart';
import '../screens/routes_screen.dart';
import '../widgets/floz_logo.dart';
import '../widgets/ios_group.dart';
import '../widgets/nori_crypto_sheet.dart';
import 'desktop_chrome.dart';
import 'desktop_connections_view.dart';
import 'desktop_home_view.dart';
import 'desktop_locations_view.dart';
import 'desktop_settings_view.dart';

/// macOS 26 Tahoe Liquid Glass desktop shell for Nori on Windows (Mihomo core).
class NoriDesktopShell extends StatefulWidget {
  const NoriDesktopShell({
    super.key,
    required this.ctrl,
    this.initialIndex = 0,
    this.enableNativeWindow = true,
    this.initialDeepLink,
    this.previewConnections,
  });

  final FlozController ctrl;
  final int initialIndex;
  final bool enableNativeWindow;
  final String? initialDeepLink;
  final MihomoConnectionsSnapshot? previewConnections;

  @override
  State<NoriDesktopShell> createState() => _NoriDesktopShellState();
}

class _NoriDesktopShellState extends State<NoriDesktopShell>
    with WindowListener, TrayListener {
  late int _tab = widget.initialIndex;

  static const _tabs = [
    (Icons.space_dashboard_rounded, 'Обзор'),
    (Icons.public_rounded, 'Локации'),
    (Icons.hub_rounded, 'Соединения'),
    (Icons.alt_route_rounded, 'Маршруты'),
    (Icons.verified_user_rounded, 'Проверки'),
    (Icons.tune_rounded, 'Настройки'),
  ];

  @override
  void initState() {
    super.initState();
    widget.ctrl.addListener(_onCtrlChanged);
    if (widget.enableNativeWindow && WindowsSystemProxy.isWindowsDesktop) {
      windowManager.addListener(this);
      trayManager.addListener(this);
      unawaited(_initTray());
    }
    if (widget.initialDeepLink != null && widget.initialDeepLink!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          handleNoriDeepLink(context, widget.ctrl, widget.initialDeepLink!);
        }
      });
    }
  }

  void _onCtrlChanged() {
    if (mounted) setState(() {});
    if (widget.enableNativeWindow && WindowsSystemProxy.isWindowsDesktop) {
      unawaited(_syncTrayMenu());
    }
  }

  Future<void> _initTray() async {
    try {
      await windowManager.setPreventClose(true);
      await trayManager.setIcon('assets/images/app_icon.ico');
      await trayManager.setToolTip('Nori VPN');
      await _syncTrayMenu();
    } catch (_) {}
  }

  Future<void> _syncTrayMenu() async {
    final connected = widget.ctrl.status == TunnelStatus.connected;
    final menu = Menu(
      items: [
        MenuItem(
          key: 'toggle_vpn',
          label: connected ? 'Отключить VPN' : 'Подключить VPN',
        ),
        MenuItem.checkbox(
          key: 'toggle_proxy',
          label: 'Системный прокси',
          checked: widget.ctrl.settings.systemProxyEnabled,
        ),
        MenuItem.separator(),
        MenuItem(key: 'show', label: 'Открыть Nori'),
        MenuItem(key: 'quit', label: 'Выйти из Nori'),
      ],
    );
    try {
      await trayManager.setContextMenu(menu);
    } catch (_) {}
  }

  @override
  void onWindowClose() async {
    if (widget.ctrl.settings.minimizeToTray) {
      await windowManager.hide();
    } else {
      await _quitCleanly();
    }
  }

  @override
  void onTrayIconMouseDown() async {
    final vis = await windowManager.isVisible();
    if (vis) {
      await windowManager.focus();
    } else {
      await windowManager.show();
      await windowManager.focus();
    }
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'toggle_vpn':
        widget.ctrl.toggleConnect();
        break;
      case 'toggle_proxy':
        await widget.ctrl.setDesktopSystemProxy(!widget.ctrl.settings.systemProxyEnabled);
        break;
      case 'show':
        await windowManager.show();
        await windowManager.focus();
        break;
      case 'quit':
        await _quitCleanly();
        break;
    }
  }

  Future<void> _quitCleanly() async {
    await widget.ctrl.shutdownDesktopCleanly();
    if (widget.enableNativeWindow && WindowsSystemProxy.isWindowsDesktop) {
      await trayManager.destroy();
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    }
  }

  @override
  void dispose() {
    widget.ctrl.removeListener(_onCtrlChanged);
    if (widget.enableNativeWindow && WindowsSystemProxy.isWindowsDesktop) {
      windowManager.removeListener(this);
      trayManager.removeListener(this);
    }
    super.dispose();
  }

  Future<void> _openImportDialog() async {
    final textCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    bool busy = false;
    String? err;

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Закрыть',
      barrierColor: const Color(0xA803060C),
      pageBuilder: (ctx, _, _) => Center(
        child: Material(
          type: MaterialType.transparency,
          child: StatefulBuilder(
            builder: (ctx, setDlg) => SizedBox(
              width: 470,
              child: DesktopGlassCard(
                borderRadius: 24,
                highlighted: true,
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Импорт профиля в Nori',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: FlozColors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Поддерживаются подписки https://, Clash YAML, ключи vless://, hy2://, trojan://, vmess://, ss:// и защищённые ссылки nori://crypt2/.',
                      style: TextStyle(fontSize: 12.4, color: FlozColors.secondary, height: 1.38),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: textCtrl,
                      maxLines: 4,
                      minLines: 2,
                      style: const TextStyle(fontSize: 13, color: FlozColors.ink),
                      decoration: const InputDecoration(
                        hintText: 'Вставьте ссылку подписки, nori://crypt2/... или ключ',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nameCtrl,
                      style: const TextStyle(fontSize: 13, color: FlozColors.ink),
                      decoration: const InputDecoration(
                        hintText: 'Название профиля (необязательно)',
                      ),
                    ),
                    if (err != null) ...[
                      const SizedBox(height: 8),
                      Text(err!, style: const TextStyle(fontSize: 12, color: FlozColors.coral)),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: busy ? null : () => Navigator.of(ctx).pop(),
                          child: const Text('Отмена'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: busy
                              ? null
                              : () async {
                                  final raw = textCtrl.text.trim();
                                  if (raw.isEmpty) {
                                    setDlg(() => err = 'Вставьте ссылку или ключ');
                                    return;
                                  }
                                  if (NoriCryptoLink.parseDeepLink(raw) != null) {
                                    Navigator.of(ctx).pop();
                                    if (mounted) {
                                      await handleNoriDeepLink(
                                        context,
                                        widget.ctrl,
                                        raw,
                                        customName: nameCtrl.text.trim(),
                                      );
                                    }
                                    return;
                                  }
                                  setDlg(() {
                                    busy = true;
                                    err = null;
                                  });
                                  final msg = await widget.ctrl.importInput(
                                    raw,
                                    customName: nameCtrl.text.trim(),
                                    allowCustomKeys: true,
                                  );
                                  if (ctx.mounted) {
                                    Navigator.of(ctx).pop();
                                  }
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(msg)),
                                    );
                                  }
                                },
                          icon: busy
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.download_rounded, size: 17),
                          label: const Text('Импортировать'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final connected = ctrl.status == TunnelStatus.connected;

    Widget dragWrap(Widget child) =>
        widget.enableNativeWindow && WindowsSystemProxy.isWindowsDesktop
            ? DragToMoveArea(child: child)
            : child;

    return Scaffold(
      backgroundColor: FlozColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          DesktopAmbientCanvas(connected: connected),
          Row(
            children: [
              // LEFT TRANSLUCENT MACOS SIDEBAR
              Container(
                width: 224,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xD80A1220), Color(0xE8070D17)],
                  ),
                  border: Border(
                    right: BorderSide(color: Color(0x1EFFFFFF), width: 0.9),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // macOS Traffic Lights + draggable top header
                    dragWrap(
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MacTrafficLights(
                              onClose: () async {
                                if (widget.enableNativeWindow &&
                                    WindowsSystemProxy.isWindowsDesktop) {
                                  await windowManager.close();
                                }
                              },
                              onMinimize: () async {
                                if (widget.enableNativeWindow &&
                                    WindowsSystemProxy.isWindowsDesktop) {
                                  await windowManager.minimize();
                                }
                              },
                              onMaximize: () async {
                                if (widget.enableNativeWindow &&
                                    WindowsSystemProxy.isWindowsDesktop) {
                                  if (await windowManager.isMaximized()) {
                                    await windowManager.unmaximize();
                                  } else {
                                    await windowManager.maximize();
                                  }
                                }
                              },
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                const FlozWordmark(fontSize: 21),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(99),
                                    color: FlozColors.mint.withValues(alpha: 0.14),
                                    border: Border.all(
                                      color: FlozColors.mint.withValues(alpha: 0.34),
                                      width: 0.7,
                                    ),
                                  ),
                                  child: const Text(
                                    'PC',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: FlozColors.mintSoft,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 6),

                    // Sidebar navigation items
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        itemCount: _tabs.length,
                        itemBuilder: (_, idx) {
                          final (icon, label) = _tabs[idx];
                          final active = _tab == idx;
                          String? trailing;
                          if (idx == 1 && ctrl.visibleServers.isNotEmpty) {
                            trailing = '${ctrl.visibleServers.length}';
                          }
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: _SidebarNavItem(
                              icon: icon,
                              label: label,
                              trailing: trailing,
                              active: active,
                              onTap: () => setState(() => _tab = idx),
                            ),
                          );
                        },
                      ),
                    ),

                    // Bottom Live Status Pill inside sidebar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
                      child: DesktopGlassCard(
                        borderRadius: 16,
                        highlighted: connected,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            if (ctrl.activeServer != null)
                              CountrySquircle(code: ctrl.activeServer!.country, size: 30)
                            else
                              const Icon(Icons.shield_rounded, size: 24, color: FlozColors.mint),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ctrl.activeServer?.displayName ?? 'Нет профиля',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: FlozColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  ValueListenableBuilder<(int down, int up)>(
                                    valueListenable: ctrl.liveSpeedNotifier,
                                    builder: (_, sp, _) => Text(
                                      connected
                                          ? '↓ ${formatSpeedBps(sp.$1)}'
                                          : 'Отключено',
                                      style: TextStyle(
                                        fontSize: 10.8,
                                        color: connected
                                            ? FlozColors.mintMid
                                            : FlozColors.tertiary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: ctrl.toggleConnect,
                              icon: Icon(
                                Icons.power_settings_new_rounded,
                                size: 18,
                                color: connected ? FlozColors.mint : FlozColors.secondary,
                              ),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // RIGHT MAIN MACOS CONTENT PANE
              Expanded(
                child: Column(
                  children: [
                    // macOS Frosted Top Toolbar (draggable)
                    dragWrap(
                      Container(
                        height: 58,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Color(0x16FFFFFF), width: 0.8),
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              _tabs[_tab].$2,
                              style: const TextStyle(
                                fontSize: 18.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                                color: FlozColors.ink,
                              ),
                            ),
                            const Spacer(),
                            // Apple macOS segmented Routing Mode pill
                            _RoutingModeSegmented(
                              mode: ctrl.routingMode,
                              onChanged: ctrl.setRoutingMode,
                            ),
                            const SizedBox(width: 10),
                            DesktopPillButton(
                              icon: Icons.lan_rounded,
                              label: 'Прокси',
                              active: ctrl.settings.systemProxyEnabled && connected,
                              onTap: () => ctrl.setDesktopSystemProxy(
                                !ctrl.settings.systemProxyEnabled,
                              ),
                            ),
                            const SizedBox(width: 8),
                            DesktopPillButton(
                              icon: Icons.add_rounded,
                              label: 'Импорт',
                              active: true,
                              onTap: _openImportDialog,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Active Tab Body
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: KeyedSubtree(
                          key: ValueKey(_tab),
                          child: _buildBody(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_tab) {
      case 0:
        return DesktopHomeView(
          ctrl: widget.ctrl,
          onOpenLocations: () => setState(() => _tab = 1),
          onOpenImport: _openImportDialog,
        );
      case 1:
        return DesktopLocationsView(
          ctrl: widget.ctrl,
          onOpenImport: _openImportDialog,
        );
      case 2:
        return DesktopConnectionsView(
          ctrl: widget.ctrl,
          previewSnapshot: widget.previewConnections,
        );
      case 3:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: RoutesScreen(ctrl: widget.ctrl),
          ),
        );
      case 4:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: ChecksScreen(ctrl: widget.ctrl),
          ),
        );
      case 5:
        return DesktopSettingsView(ctrl: widget.ctrl);
      default:
        return DesktopHomeView(
          ctrl: widget.ctrl,
          onOpenLocations: () => setState(() => _tab = 1),
          onOpenImport: _openImportDialog,
        );
    }
  }
}

class _SidebarNavItem extends StatefulWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final String? trailing;

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            gradient: widget.active
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0x3638BDF8), Color(0x1C0284C7)],
                  )
                : null,
            color: widget.active
                ? null
                : (_hover ? const Color(0x14FFFFFF) : Colors.transparent),
            border: Border.all(
              color: widget.active
                  ? FlozColors.mint.withValues(alpha: 0.44)
                  : Colors.transparent,
              width: 0.85,
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 17.5,
                color: widget.active ? FlozColors.mint : FlozColors.secondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13.4,
                    fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                    color: widget.active ? FlozColors.ink : FlozColors.secondary,
                  ),
                ),
              ),
              if (widget.trailing != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: widget.active
                        ? FlozColors.mint.withValues(alpha: 0.24)
                        : const Color(0x14FFFFFF),
                  ),
                  child: Text(
                    widget.trailing!,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: widget.active ? FlozColors.mintSoft : FlozColors.tertiary,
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

class _RoutingModeSegmented extends StatelessWidget {
  const _RoutingModeSegmented({
    required this.mode,
    required this.onChanged,
  });

  final RoutingMode mode;
  final ValueChanged<RoutingMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: const Color(0x14FFFFFF),
        border: Border.all(color: const Color(0x20FFFFFF), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: RoutingMode.values.map((m) {
          final active = m == mode;
          return GestureDetector(
            onTap: () => onChanged(m),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  color: active ? FlozColors.mint.withValues(alpha: 0.24) : Colors.transparent,
                  border: Border.all(
                    color: active ? FlozColors.mint.withValues(alpha: 0.45) : Colors.transparent,
                    width: 0.75,
                  ),
                ),
                child: Text(
                  m.label,
                  style: TextStyle(
                    fontSize: 11.8,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? FlozColors.ink : FlozColors.secondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
