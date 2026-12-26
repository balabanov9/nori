import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../../models/floz_models.dart';
import '../../services/mihomo_models.dart';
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
import 'desktop_dialogs.dart';
import 'desktop_home_view.dart';
import 'desktop_locations_view.dart';
import 'desktop_settings_view.dart';

/// macOS 26 Tahoe Liquid Glass desktop shell for Nori on Windows (Mihomo core).
class NoriDesktopShell extends StatefulWidget {
  const NoriDesktopShell({
    super.key,
    required this.ctrl,
    this.initialIndex = 0,
    this.initialSidebarCollapsed = false,
    this.enableNativeWindow = true,
    this.initialDeepLink,
    this.previewConnections,
  });

  final FlozController ctrl;
  final int initialIndex;
  final bool initialSidebarCollapsed;
  final bool enableNativeWindow;
  final String? initialDeepLink;
  final MihomoConnectionsSnapshot? previewConnections;

  @override
  State<NoriDesktopShell> createState() => _NoriDesktopShellState();
}

class _NoriDesktopShellState extends State<NoriDesktopShell>
    with WindowListener, TrayListener {
  bool _trayReady = false;
  bool _quitting = false;
  (TunnelStatus, bool)? _trayState;

  late int _tab = widget.initialIndex;
  late bool _sidebarCollapsed = widget.initialSidebarCollapsed;

  static const _appleCurve = Cubic(0.22, 1.0, 0.36, 1.0);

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
    if (_trayReady && !_quitting) {
      unawaited(_syncTrayMenu());
    }
  }

  Future<void> _initTray() async {
    try {
      await windowManager.setPreventClose(true);
      await trayManager.setIcon('assets/images/app_icon.ico');
      await trayManager.setToolTip('Nori VPN');
      _trayReady = true;
      await _syncTrayMenu();
    } catch (_) {
      // A minimized launch must remain reachable if installing the icon fails.
      await windowManager.show();
    }
  }

  Future<void> _syncTrayMenu() async {
    final state = (widget.ctrl.status, widget.ctrl.settings.systemProxyEnabled);
    if (_trayState == state) return;
    _trayState = state;
    final menu = Menu(
      items: [
        MenuItem(
          key: 'toggle_vpn',
          label: switch (state.$1) {
            TunnelStatus.connected => 'Отключить VPN',
            TunnelStatus.connecting => 'Отменить подключение',
            TunnelStatus.disconnected => 'Подключить VPN',
          },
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
    } catch (_) {
      _trayState = null;
    }
  }

  Future<void> _smoothHideToTray() async {
    try {
      for (final op in const [0.82, 0.55, 0.25, 0.0]) {
        await windowManager.setOpacity(op);
        await Future<void>.delayed(const Duration(milliseconds: 18));
      }
      await windowManager.hide();
      await windowManager.setOpacity(1.0);
    } catch (_) {
      await windowManager.hide();
    }
  }

  Future<void> _smoothShowFromTray() async {
    try {
      await windowManager.setOpacity(0.0);
      await windowManager.show();
      await windowManager.focus();
      for (final op in const [0.30, 0.65, 0.90, 1.0]) {
        await windowManager.setOpacity(op);
        await Future<void>.delayed(const Duration(milliseconds: 18));
      }
    } catch (_) {
      await windowManager.show();
      await windowManager.focus();
    }
  }

  @override
  void onWindowClose() async {
    if (_trayReady && widget.ctrl.settings.minimizeToTray) {
      await _smoothHideToTray();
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
      await _smoothShowFromTray();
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
        await _smoothShowFromTray();
        break;
      case 'quit':
        await _quitCleanly();
        break;
    }
  }

  Future<void> _quitCleanly() async {
    if (_quitting) return;
    _quitting = true;
    await widget.ctrl.shutdownDesktopCleanly();
    if (widget.enableNativeWindow && WindowsSystemProxy.isWindowsDesktop) {
      if (_trayReady) {
        try { await trayManager.destroy(); } catch (_) {}
      }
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

  Future<void> _openImportDialog() => showMacImportDialog(context, widget.ctrl);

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
              // LEFT TRANSLUCENT COLLAPSIBLE MACOS SIDEBAR (224px <-> 74px)
              AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: _appleCurve,
                width: _sidebarCollapsed ? 78 : 224,
                clipBehavior: Clip.hardEdge,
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
                // Lay out at the destination width. The animated parent's
                // clip reveals the labels without squeezing them into 78 px.
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: _sidebarCollapsed ? 77 : 223,
                  maxWidth: _sidebarCollapsed ? 77 : 223,
                  child: Column(
                  crossAxisAlignment: _sidebarCollapsed
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    // macOS Traffic Lights + Collapse Toggle + Brand
                    dragWrap(
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          _sidebarCollapsed ? 10 : 16,
                          16,
                          _sidebarCollapsed ? 10 : 14,
                          12,
                        ),
                        child: Column(
                          crossAxisAlignment: _sidebarCollapsed
                              ? CrossAxisAlignment.center
                              : CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: _sidebarCollapsed
                                  ? MainAxisAlignment.center
                                  : MainAxisAlignment.spaceBetween,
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
                                if (!_sidebarCollapsed)
                                  _SidebarToggleBtn(
                                    collapsed: false,
                                    onTap: () => setState(() => _sidebarCollapsed = true),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            if (_sidebarCollapsed)
                              Column(
                                children: [
                                  const FlozLogoMark(size: 26, withGlow: true),
                                  const SizedBox(height: 10),
                                  _SidebarToggleBtn(
                                    collapsed: true,
                                    onTap: () => setState(() => _sidebarCollapsed = false),
                                  ),
                                ],
                              )
                            else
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
                        padding: EdgeInsets.symmetric(
                          horizontal: _sidebarCollapsed ? 10 : 12,
                          vertical: 4,
                        ),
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
                              collapsed: _sidebarCollapsed,
                              onTap: () => setState(() => _tab = idx),
                            ),
                          );
                        },
                      ),
                    ),

                    // Bottom Live Status Pill inside sidebar
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        _sidebarCollapsed ? 10 : 12,
                        8,
                        _sidebarCollapsed ? 10 : 12,
                        14,
                      ),
                      child: _sidebarCollapsed
                          ? Tooltip(
                              message: connected
                                  ? '${ctrl.activeServer?.displayName ?? 'Подключён'} · Нажмите для отключения'
                                  : 'Нажмите для подключения',
                              child: GestureDetector(
                                onTap: ctrl.toggleConnect,
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: DesktopGlassCard(
                                    borderRadius: 15,
                                    highlighted: connected,
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    child: Center(
                                      child: Icon(
                                        Icons.power_settings_new_rounded,
                                        size: 20,
                                        color: connected ? FlozColors.mint : FlozColors.secondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : DesktopGlassCard(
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
                                                : ctrl.status == TunnelStatus.connecting ? 'Подключение…' : 'Отключено',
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

                    // Active Tab Body with Apple-smooth spring fade + glide transition
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        switchInCurve: _appleCurve,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) {
                          return FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.988, end: 1.0).animate(anim),
                              child: child,
                            ),
                          );
                        },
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

class _SidebarToggleBtn extends StatefulWidget {
  const _SidebarToggleBtn({required this.collapsed, required this.onTap});

  final bool collapsed;
  final VoidCallback onTap;

  @override
  State<_SidebarToggleBtn> createState() => _SidebarToggleBtnState();
}

class _SidebarToggleBtnState extends State<_SidebarToggleBtn> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.collapsed ? 'Развернуть панель' : 'Свернуть панель',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 28,
            height: 26,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: _hover ? const Color(0x1EFFFFFF) : const Color(0x0EFFFFFF),
              border: Border.all(
                color: _hover ? const Color(0x32FFFFFF) : const Color(0x18FFFFFF),
                width: 0.75,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              widget.collapsed ? Icons.dock_rounded : Icons.view_sidebar_outlined,
              size: 15,
              color: _hover ? FlozColors.ink : FlozColors.secondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.collapsed,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool collapsed;
  final VoidCallback onTap;
  final String? trailing;

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final pill = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: const Cubic(0.22, 1.0, 0.36, 1.0),
          padding: EdgeInsets.symmetric(
            horizontal: widget.collapsed ? 0 : 12,
            vertical: 9.5,
          ),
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
          child: widget.collapsed
              ? Center(
                  child: Icon(
                    widget.icon,
                    size: 19,
                    color: widget.active ? FlozColors.mint : FlozColors.secondary,
                  ),
                )
              : Row(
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
                        maxLines: 1,
                        overflow: TextOverflow.clip,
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
    return widget.collapsed ? Tooltip(message: widget.label, child: pill) : pill;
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
                duration: const Duration(milliseconds: 160),
                curve: const Cubic(0.22, 1.0, 0.36, 1.0),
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
