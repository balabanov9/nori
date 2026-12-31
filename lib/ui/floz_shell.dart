import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/floz_models.dart';
import '../services/error_reporter.dart';
import '../services/native_status_bridge.dart';
import '../state/floz_controller.dart';
import '../theme/festive_season.dart';
import '../theme/floz_theme.dart';
import 'screens/checks_screen.dart';
import 'screens/home_screen.dart';
import 'screens/locations_screen.dart';
import 'screens/routes_screen.dart';
import 'screens/settings_screen.dart';
import 'widgets/about_sheet.dart';
import 'widgets/apple_glass_dialog.dart';
import 'widgets/error_report_sheet.dart';
import 'widgets/liquid_glass.dart';
import 'widgets/nori_crypto_sheet.dart';
import 'widgets/snowfall_overlay.dart';
import 'widgets/update_sheet.dart';

class FlozShell extends StatefulWidget {
  const FlozShell({
    super.key,
    required this.ctrl,
    this.initialIndex = 0,
    this.animateAmbient = true,
  });

  final FlozController ctrl;
  final int initialIndex;
  final bool animateAmbient;

  @override
  State<FlozShell> createState() => _FlozShellState();
}

class _FlozShellState extends State<FlozShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late int _tab = widget.initialIndex;
  late final PageController _pageCtrl =
      PageController(initialPage: widget.initialIndex);
  late final ValueNotifier<double> _pageProgress =
      ValueNotifier<double>(widget.initialIndex.toDouble());
  bool _lensDragging = false;
  bool _programmaticNav = false;
  bool _deepLinkBusy = false;
  late final AnimationController _lensPop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  static const _items = [
    (Icons.shield_outlined, Icons.shield_rounded, 'Главная'),
    (Icons.public_outlined, Icons.public_rounded, 'Локации'),
    (Icons.network_check_rounded, Icons.network_check_rounded, 'Тест'),
    (Icons.alt_route_outlined, Icons.alt_route_rounded, 'Правила'),
    (Icons.settings_outlined, Icons.settings_rounded, 'Опции'),
  ];

  void _syncPageProgress() {
    if (!_pageCtrl.hasClients) return;
    final p = _pageCtrl.page;
    if (p != null) {
      final clamped = p.clamp(0.0, (_items.length - 1).toDouble());
      if ((_pageProgress.value - clamped).abs() > 0.0005) {
        _pageProgress.value = clamped;
      }
    }
  }

  Future<void> _checkAnnouncements() async {
    if (!NativeStatusBridge.isSupported) return;
    // Deliver maintenance pushes strictly as native Android status-bar notifications (no in-app popup).
    await NativeStatusBridge.checkAnnouncementsNow();
  }

  void _onQuickConnectTile() {
    if (!mounted) return;
    if (widget.ctrl.status == TunnelStatus.disconnected &&
        widget.ctrl.servers.isNotEmpty) {
      widget.ctrl.toggleConnect();
    }
  }

  void _onIncomingDeepLink(String uri) {
    if (_deepLinkBusy || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _deepLinkBusy) return;
      _deepLinkBusy = true;
      try {
        await handleNoriDeepLink(context, widget.ctrl, uri);
      } finally {
        _deepLinkBusy = false;
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageCtrl.addListener(_syncPageProgress);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await NativeStatusBridge.listenDeepLinks(_onIncomingDeepLink);
      NativeStatusBridge.listenQuickConnect(_onQuickConnectTile);
      if (mounted) await _checkAnnouncements();
    });
    // Allow direct browser previews (?preview=update | error | about | config | disclaimer)
    // while keeping auto-checks strictly disabled on normal launches.
    if (kIsWeb) {
      final preview = Uri.base.queryParameters['preview'];
      if (preview == 'update') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showFlozUpdateSheet(context);
        });
      } else if (preview == 'about') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showFlozAboutSheet(context);
        });
      } else if (preview == 'disclaimer') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            maybeShowUnofficialNotice(
              context,
              force: true,
              onOpenAbout: () {
                if (mounted) showFlozAboutSheet(context);
              },
            );
          }
        });
      } else if (preview == 'config') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            showFlozConfigSheet(context, widget.ctrl);
          }
        });
      } else if (preview == 'error') {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final mq = MediaQuery.of(context);
          final dev = await ErrorReportService.instance.collectDeviceInfo(
            screenSize: '${mq.size.width.round()}×${mq.size.height.round()}',
            pixelRatio: mq.devicePixelRatio.toStringAsFixed(1),
          );
          if (!mounted) return;
          showFlozErrorReportSheet(
            context,
            draft: ErrorReportDraft.previewSample(
              deviceInfo: dev,
              appContext: widget.ctrl.buildSafeErrorContext(),
            ),
          );
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.ctrl.syncNativeVpnState();
      widget.ctrl.refreshIslandPermission();
      widget.ctrl.refreshDisplayPerf();
      _checkAnnouncements();
    }
  }

  @override
  void dispose() {
    NativeStatusBridge.detachDeepLinks(_onIncomingDeepLink);
    NativeStatusBridge.detachQuickConnect(_onQuickConnectTile);
    WidgetsBinding.instance.removeObserver(this);
    _pageCtrl.removeListener(_syncPageProgress);
    _pageCtrl.dispose();
    _pageProgress.dispose();
    _lensPop.dispose();
    super.dispose();
  }

  void _selectTab(int next, {bool animate = true}) {
    final target = next.clamp(0, _items.length - 1);
    if (target == _tab && (!_pageCtrl.hasClients || (_pageCtrl.page ?? _tab).round() == target)) {
      _lensPop.forward(from: 0);
      return;
    }
    _tab = target;
    _lensPop.forward(from: 0);
    if (_pageCtrl.hasClients) {
      final distance = ((_pageCtrl.page ?? target.toDouble()) - target).abs();
      if (animate) {
        _programmaticNav = true;
        final ms = (260 + (distance * 35).round()).clamp(260, 380);
        _pageCtrl
            .animateToPage(
              target,
              duration: Duration(milliseconds: ms),
              curve: const Cubic(0.22, 1.0, 0.36, 1.0),
            )
            .whenComplete(() => _programmaticNav = false);
      } else {
        _pageCtrl.jumpToPage(target);
      }
    } else {
      _pageProgress.value = target.toDouble();
      setState(() {});
    }
  }

  Widget _buildTab(int index) => switch (index) {
        0 => HomeScreen(
            key: const ValueKey('tab_0'),
            ctrl: widget.ctrl,
            onOpenLocations: () => _selectTab(1),
            onOpenImport: () => showFlozImportSheet(context, widget.ctrl),
          ),
        1 => KeyedSubtree(
            key: const ValueKey('tab_1'),
            child: LocationsScreen(key: ValueKey(widget.ctrl.primarySub?.id), ctrl: widget.ctrl),
          ),
        2 => ChecksScreen(key: const ValueKey('tab_2'), ctrl: widget.ctrl),
        3 => RoutesScreen(key: const ValueKey('tab_3'), ctrl: widget.ctrl),
        _ => SettingsScreen(key: const ValueKey('tab_4'), ctrl: widget.ctrl),
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final isOn = widget.ctrl.status == TunnelStatus.connected;

        return Scaffold(
          extendBody: true,
          backgroundColor: FlozColors.bgDeep,
          body: Stack(
            children: [
              EmeraldAmbientField(
                boost: isOn,
                animate: widget.animateAmbient && widget.ctrl.settings.ambientEffects,
              ),
              if (FestiveSeason.isDecember() && widget.ctrl.settings.seasonalSnow)
                SnowfallOverlay(
                  animate: widget.animateAmbient && widget.ctrl.settings.ambientEffects,
                  boost: isOn,
                ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  // Smooth 120Hz swipeable PageView with per-page RepaintBoundary + KeepAlive:
                  // zero rebuilds while dragging, preserved scroll offsets, magnetic snap,
                  // and 1-to-1 tracking with the bottom liquid droplet lens.
                  child: PageView.builder(
                    controller: _pageCtrl,
                    itemCount: _items.length,
                    physics: const BouncingScrollPhysics(),
                    allowImplicitScrolling: false,
                    onPageChanged: (i) {
                      final changed = i != _tab;
                      _tab = i;
                      if (changed && !_programmaticNav && !_lensDragging) {
                        HapticFeedback.selectionClick();
                        _lensPop.forward(from: 0);
                      }
                      if (mounted) setState(() {});
                    },
                    itemBuilder: (context, i) => _KeepAliveTabPage(
                      child: RepaintBoundary(
                        child: TickerMode(
                          enabled: i == _tab,
                          child: _buildTab(i),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Soft bottom fade scrim so scrolled lists glide smoothly under the glass capsule
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 98,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x0004070C),
                          Color(0xB804070C),
                          Color(0xF004070C),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // iOS 26 floating Liquid Glass capsule tab bar with finger-tracked droplet lens
              Positioned(
                left: 14,
                right: 14,
                bottom: 14 + MediaQuery.paddingOf(context).bottom,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 432),
                    child: RepaintBoundary(
                      child: LayoutBuilder(
                        builder: (ctx, box) {
                          void scrubByDx(double dx) {
                            if (!_pageCtrl.hasClients) return;
                            final maxIdx = (_items.length - 1).toDouble();
                            final raw = ((dx / box.maxWidth) * _items.length - 0.5)
                                .clamp(0.0, maxIdx);
                            final vp = _pageCtrl.position.viewportDimension;
                            if (vp > 0) {
                              _pageCtrl.jumpTo(raw * vp);
                            }
                            final nearest = raw.round();
                            if (nearest != _tab) {
                              HapticFeedback.selectionClick();
                              _tab = nearest;
                            }
                          }

                          void snapCapsule() {
                            if (!_lensDragging) return;
                            setState(() => _lensDragging = false);
                            final target = _pageProgress.value
                                .round()
                                .clamp(0, _items.length - 1);
                            _selectTab(target, animate: true);
                          }

                          return GestureDetector(
                            onHorizontalDragStart: (d) {
                              setState(() => _lensDragging = true);
                              scrubByDx(d.localPosition.dx);
                            },
                            onHorizontalDragUpdate: (d) => scrubByDx(d.localPosition.dx),
                            onHorizontalDragEnd: (_) => snapCapsule(),
                            onHorizontalDragCancel: snapCapsule,
                            child: AnimatedBuilder(
                              animation: Listenable.merge([_lensPop, _pageProgress]),
                              builder: (_, _) {
                                final p = _pageProgress.value;
                                final activeIdx = p.round().clamp(0, _items.length - 1);
                                // Continuous mid-swipe stretch for liquid glass glide feel
                                final glide = (p - p.round()).abs() * 2.0;
                                final t = _lensPop.value;
                                final pop = Curves.easeOut.transform(
                                  (t < 0.45 ? t / 0.45 : (1.0 - t) / 0.55)
                                      .clamp(0.0, 1.0),
                                );
                                final lensScaleX = _lensDragging
                                    ? 1.18
                                    : 1.0 + pop * 0.14 + glide * 0.10;
                                final lensScaleY = _lensDragging
                                    ? 1.14
                                    : 1.0 + pop * 0.12 - glide * 0.04;

                                return LiquidGlass(
                                  borderRadius: 32,
                                  enableBlur: false,
                                  shadow: false,
                                  tint: const Color(0xE00F1C2E),
                                  tintBottom: const Color(0xEB08101C),
                                  rimColor: const Color(0x52FFFFFF),
                                  emeraldGlow: isOn,
                                  padding: const EdgeInsets.all(5),
                                  child: SizedBox(
                                    height: 54,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        // Finger-tracked translucent liquid glass droplet lens
                                        Align(
                                          alignment: Alignment(-1.0 + (p * 0.5), 0),
                                          child: FractionallySizedBox(
                                            widthFactor: 1 / _items.length,
                                            heightFactor: 1.0,
                                            child: Transform(
                                              alignment: Alignment.center,
                                              transform: Matrix4.diagonal3Values(
                                                lensScaleX,
                                                lensScaleY,
                                                1.0,
                                              ),
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  borderRadius: BorderRadius.circular(28),
                                                  gradient: LinearGradient(
                                                    begin: Alignment.topLeft,
                                                    end: Alignment.bottomRight,
                                                    colors: [
                                                      Colors.white.withValues(
                                                        alpha: 0.16 +
                                                            pop * 0.14 +
                                                            glide * 0.08 +
                                                            (_lensDragging ? 0.16 : 0),
                                                      ),
                                                      FlozColors.mint.withValues(
                                                        alpha: 0.22 + pop * 0.10,
                                                      ),
                                                    ],
                                                  ),
                                                  border: Border.all(
                                                    color: Colors.white.withValues(
                                                      alpha: 0.30 +
                                                          pop * 0.30 +
                                                          glide * 0.16 +
                                                          (_lensDragging ? 0.25 : 0),
                                                    ),
                                                    width: 1.0,
                                                  ),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: FlozColors.mint.withValues(
                                                        alpha: 0.16 +
                                                            pop * 0.12 +
                                                            (_lensDragging ? 0.14 : 0),
                                                      ),
                                                      blurRadius: 12,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Row(
                                          children: List.generate(_items.length, (i) {
                                            final item = _items[i];
                                            final sel = i == activeIdx;
                                            return Expanded(
                                              child: GestureDetector(
                                                behavior: HitTestBehavior.opaque,
                                                onTap: () => _selectTab(i),
                                                child: AnimatedScale(
                                                  scale: sel
                                                      ? (_lensDragging
                                                          ? 1.12
                                                          : 1.05 + pop * 0.06)
                                                      : 1.0,
                                                  duration: const Duration(milliseconds: 160),
                                                  curve: Curves.easeOutBack,
                                                  child: Column(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    children: [
                                                      Icon(
                                                        sel ? item.$2 : item.$1,
                                                        size: 21,
                                                        color: sel
                                                            ? FlozColors.mintSoft
                                                            : const Color(0xFF94A3B8),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        item.$3,
                                                        maxLines: 1,
                                                        style: TextStyle(
                                                          fontSize: 9.8,
                                                          fontWeight: sel
                                                              ? FontWeight.w700
                                                              : FontWeight.w500,
                                                          color: sel
                                                              ? FlozColors.mintSoft
                                                              : const Color(0xFF7B8CA3),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            );
                                          }),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _KeepAliveTabPage extends StatefulWidget {
  const _KeepAliveTabPage({required this.child});

  final Widget child;

  @override
  State<_KeepAliveTabPage> createState() => _KeepAliveTabPageState();
}

class _KeepAliveTabPageState extends State<_KeepAliveTabPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
