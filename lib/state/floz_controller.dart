import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/floz_models.dart';
import '../services/auto_select_engine.dart';
import '../services/mihomo_config.dart';
import '../services/mihomo_engine.dart';
import '../services/windows_system_proxy.dart';
import '../services/error_reporter.dart';
import '../services/link_parser.dart';
import '../services/device_vault.dart';
import '../services/nori_crypto_link.dart';
import '../services/native_status_bridge.dart';
import '../services/ping_service.dart';
import '../services/service_checker.dart';
import '../services/storage_service.dart';
import '../services/subscription_service.dart';
import '../services/xray_config.dart';
import '../services/xray_core_client.dart';

class FlozController extends ChangeNotifier {
  FlozController({
    StorageService? storage,
    bool seedDemo = true,
    MihomoEngine? desktopEngine,
    Future<bool> Function(int)? enableProxy,
    Future<bool> Function()? restoreProxy,
  })  : mihomo = desktopEngine ?? MihomoEngine(),
        _enableProxy = enableProxy ?? WindowsSystemProxy.enableSystemProxy,
        _restoreProxy = restoreProxy ?? WindowsSystemProxy.disableSystemProxy,
        _storage = storage ?? StorageService(),
        _seedDemo = seedDemo {
    serviceResults = ServiceChecker.defaultTargets
        .map((t) => ServiceCheckResult(target: t))
        .toList();
    if (seedDemo) _loadDemoData();
  }

  final StorageService _storage;
  final bool _seedDemo;
  final AutoSelectEngine autoSelect = AutoSelectEngine();
  final MihomoEngine mihomo;
  final Future<bool> Function(int) _enableProxy;
  final Future<bool> Function() _restoreProxy;
  Future<void> _desktopQueue = Future<void>.value();
  bool _desktopClosed = false;
  bool _desktopTunActive = false;
  bool get desktopTunActive => _desktopTunActive;
  final ValueNotifier<(int down, int up)> liveSpeedNotifier = ValueNotifier((0, 0));
  final ValueNotifier<List<(int down, int up)>> trafficHistoryNotifier =
      ValueNotifier(List.filled(40, (0, 0)));
  int sessionDownBytes = 0;
  int sessionUpBytes = 0;
  bool get isDesktopWindows => WindowsSystemProxy.isWindowsDesktop &&
      defaultTargetPlatform == TargetPlatform.windows;
  bool get isWindowsAdmin => WindowsSystemProxy.isRunningAsAdmin();

  /// Optional error hook wired by main.dart to display the Liquid Glass error reporter.
  void Function(String source, String title, Object error, [StackTrace? stack])?
      onErrorEvent;

  List<ServerNode> servers = [];
  List<SubscriptionInfo> subscriptions = [];
  String? activeServerId;
  String? selectedSubscriptionId;
  RoutingMode routingMode = RoutingMode.rule;
  FlozSettings settings = FlozSettings();
  String deviceHwid = 'NORI-DEMO-2026-0001';

  TunnelStatus status = TunnelStatus.disconnected;
  Duration sessionDuration = Duration.zero;
  /// Dedicated notifier so the 1s clock tick ONLY repaints the timer Text (zero full-app rebuilds!).
  final ValueNotifier<Duration> sessionDurationNotifier = ValueNotifier(Duration.zero);
  bool islandPermissionMissing = false;
  bool islandSupportsNative = false;
  bool islandCanPostPromoted = false;
  String? islandWarning;
  bool isPowerSaveMode = false;
  double refreshRateHz = 0;
  double maxRefreshRateHz = 0;
  bool isPingingAll = false;
  int pingTotal = 0;
  int pingCompleted = 0;
  final Set<String> _pingingNodeIds = {};
  int _pingRunSeq = 0;
  bool isImporting = false;
  bool checkingCore = false;
  bool isCheckingServices = false;
  bool checksArePreviewSample = false;
  String? lastVpnError;
  String? exitIp;
  DateTime? lastCheckAt;
  String? cachedXrayJson;
  String? customXrayJson;

  bool isPingingNode(String id) => _pingingNodeIds.contains(id);

  bool get hasCustomXray =>
      activeServer?.locked != true && customXrayJson != null && customXrayJson!.trim().isNotEmpty;

  XrayProbeStatus xrayStatus = const XrayProbeStatus(
    socksUp: false,
    httpUp: false,
    apiUp: false,
    label: 'Демон Xray не запущен на 127.0.0.1:10808',
  );

  late List<ServiceCheckResult> serviceResults;

  Timer? _sessionTimer;
  Timer? _connectTimer;
  Timer? _persistTimer;
  Timer? _restartTimer;
  DateTime? _lastPingAt;

  ServerNode? get activeServer {
    if (servers.isEmpty) return null;
    return servers.firstWhere(
      (s) => s.id == activeServerId,
      orElse: () => servers.first,
    );
  }

  SubscriptionInfo? get primarySub {
    if (subscriptions.isEmpty) return null;
    if (selectedSubscriptionId != null) {
      for (final s in subscriptions) {
        if (s.id == selectedSubscriptionId) return s;
      }
    }
    final grp = activeServer?.group;
    if (grp == 'Вручную') return null;
    if (grp != null && grp.isNotEmpty) {
      for (final s in subscriptions) {
        if (s.name == grp) return s;
      }
    }
    return subscriptions.first;
  }

  int get primarySubIndex {
    final sub = primarySub;
    if (sub == null) return 0;
    final i = subscriptions.indexWhere((s) => s.id == sub.id);
    return i >= 0 ? i : 0;
  }

  // The viewed group can differ from the live tunnel until reconnection.
  // Never fall back to another profile when a subscription is empty.
  List<ServerNode> get visibleServers {
    final group = primarySub?.name ?? (subscriptions.isEmpty ? activeServer?.group : null);
    return servers.where((node) => node.group == (group ?? 'Вручную')).toList();
  }

  int _scopeRevision = 0;
  void _invalidateScope() {
    _scopeRevision++;
    _lastPingAt = null;
    if (isPingingAll) {
      cancelPingAll(notify: false);
    }
  }

  /// Immediately stops an in-progress batch ping and terminates its native libxray probe.
  void cancelPingAll({bool notify = true}) {
    if (!isPingingAll && _pingingNodeIds.isEmpty) return;
    _pingRunSeq++;
    isPingingAll = false;
    pingTotal = 0;
    pingCompleted = 0;
    _pingingNodeIds.clear();
    if (NativeStatusBridge.isSupported) {
      unawaited(NativeStatusBridge.cancelUrlTest());
    }
    if (notify) {
      _haptic();
      notifyListeners();
    }
  }

  /// Switches the viewed subscription (Home quota card + Locations list) WITHOUT
  /// abruptly disconnecting or hijacking the currently running VPN tunnel.
  void selectSubscription(String subId) {
    final idx = subscriptions.indexWhere((s) => s.id == subId);
    if (idx < 0) return;
    selectedSubscriptionId = subId;
    _invalidateScope();
    if (status == TunnelStatus.disconnected) {
      final sub = subscriptions[idx];
      final matching = servers.where((s) => s.group == sub.name).toList();
      if (matching.isNotEmpty) {
        final best = autoSelect.pickBest(matching);
        activeServerId = (best ?? matching.first).id;
        _rebuildCachedConfig();
        _schedulePersist();
      }
    }
    _haptic();
    notifyListeners();
  }

  static String formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${p2(h)}:${p2(m)}:${p2(s)}';
  }

  String get formattedDuration => formatDuration(sessionDuration);

  Map<String, String> buildSafeErrorContext() {
    final node = activeServer;
    return {
      'status': status.name,
      'routingMode': routingMode.name,
      if (node != null) 'country': node.country,
      if (node != null && !node.locked) 'protocol': node.protocol.name,
      if (node != null && !node.locked) 'network': node.network,
      if (node != null && !node.locked) 'security': node.security,
      'serversCount': servers.length.toString(),
      'subsCount': subscriptions.length.toString(),
      'xrayReady': xrayStatus.isReady.toString(),
      'dns': settings.dnsServer,
      'cameraIsland': settings.cameraIslandEnabled.toString(),
    };
  }

  void _emitError(String source, String title, Object error, [StackTrace? stack]) {
    onErrorEvent?.call(source, title, error, stack);
  }

  String configForDisplay() {
    if (activeServer?.locked == true) return 'Защищённый профиль';
    return generateXrayJson(pretty: true);
  }

  List<ServerNode> _failoverPoolFor(ServerNode? active) {
    if (active == null || active.isDemo || !settings.autoPickFastest) {
      return const [];
    }
    final scoped = visibleServers;
    if (scoped.length < 2) return const [];
    return autoSelect.pickFailoverPool(scoped, primary: active, maxTotal: 3);
  }

  String generateXrayJson({bool pretty = true, bool ignoreCustom = false}) {
    if (!ignoreCustom && hasCustomXray) {
      try {
        final decoded = jsonDecode(customXrayJson!);
        final formatted = pretty
            ? const JsonEncoder.withIndent('  ').convert(decoded)
            : jsonEncode(decoded);
        cachedXrayJson = jsonEncode(decoded);
        return formatted;
      } catch (_) {}
    }
    final node = activeServer;
    final out = XrayConfigBuilder.buildJson(
      active: node,
      servers: servers,
      failoverNodes: _failoverPoolFor(node),
      mode: routingMode,
      settings: settings,
      pretty: pretty,
    );
    cachedXrayJson = out;
    return out;
  }

  void _rebuildCachedConfig() {
    if (hasCustomXray) {
      try {
        cachedXrayJson = jsonEncode(jsonDecode(customXrayJson!));
        return;
      } catch (_) {}
    }
    final node = activeServer;
    cachedXrayJson = XrayConfigBuilder.buildJson(
      active: node,
      servers: servers,
      failoverNodes: _failoverPoolFor(node),
      mode: routingMode,
      settings: settings,
      pretty: false,
    );
  }

  /// Validates and saves a custom Xray JSON config. Returns null on success or a Russian error.
  Future<String?> saveCustomXrayJson(String raw) async {
    if (activeServer?.locked == true) return 'Профиль защищён';
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Конфиг пуст — введите JSON или сбросьте к авто';
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (e) {
      return 'Ошибка JSON: $e';
    }
    if (decoded is! Map<String, dynamic>) {
      return 'Корень конфига должен быть JSON-объектом { ... }';
    }
    if (decoded['inbounds'] is! List || decoded['outbounds'] is! List) {
      return 'В конфиге обязательны массивы "inbounds" и "outbounds"';
    }
    customXrayJson = const JsonEncoder.withIndent('  ').convert(decoded);
    cachedXrayJson = jsonEncode(decoded);
    try {
      await _storage.saveCustomXray(customXrayJson);
    } catch (_) {}
    _restartVpnIfRunning();
    notifyListeners();
    return null;
  }

  Future<void> clearCustomXrayJson() async {
    customXrayJson = null;
    try {
      await _storage.saveCustomXray(null);
    } catch (_) {}
    _rebuildCachedConfig();
    _restartVpnIfRunning();
    notifyListeners();
  }

  void _scheduleRestartVpn() {
    if (status != TunnelStatus.connected) return;
    _restartTimer?.cancel();
    _restartTimer = Timer(const Duration(milliseconds: 300), () {
      _restartVpnIfRunning();
    });
  }

  void _restartVpnIfRunning() {
    _restartTimer?.cancel();
    if (status == TunnelStatus.connected) {
      final node = activeServer;
      if (isDesktopWindows && node != null && !node.isDemo) {
        unawaited(_reloadDesktopMihomo(node));
      } else if (NativeStatusBridge.supportsVpn && node != null && !node.isDemo) {
        _startNative(node, cachedXrayJson ?? generateXrayJson(pretty: false));
      }
    }
  }

  // A slow start or reload must never finish after a subsequent stop/start.
  Future<void> _enqueueDesktop(Future<void> Function() operation) {
    final ticket = _request;
    return _desktopQueue = _desktopQueue.then((_) => operation()).catchError(
      (Object error) {
        if (_desktopClosed || ticket != _request) return;
        if (status == TunnelStatus.disconnected) {
          lastVpnError = 'Не удалось завершить работу Mihomo';
          notifyListeners();
        } else {
          _desktopFailure('Не удалось применить настройки Mihomo');
        }
      },
    );
  }

  List<ServerNode> _desktopNodes(ServerNode node) =>
      servers.where((s) => !s.isDemo && s.group == node.group).toList();

  void _desktopFailure(String reason) {
    _stopSession();
    lastVpnError = reason;
    _emitError('mihomo', 'Ошибка подключения', reason);
    notifyListeners();
  }

  Future<void> _reloadDesktopMihomo(ServerNode node) {
    final ticket = _request;
    return _enqueueDesktop(() async {
      if (_desktopClosed || ticket != _request || node.id != activeServerId) return;
      final tun = settings.desktopTunEnabled && isWindowsAdmin;
      final err = await mihomo.reloadConfig(
        nodes: _desktopNodes(node),
        active: node,
        mode: routingMode,
        settings: settings,
        mixedPort: settings.httpPort,
        enableTun: tun,
      );
      if (ticket != _request || node.id != activeServerId) return;
      if (err != null || !mihomo.isRunning) {
        unawaited(_startDesktopMihomo(node));
        return;
      }
      _desktopTunActive = tun;
      await _applyDesktopProxy(ticket);
      if (ticket == _request) notifyListeners();
    });
  }

  Future<void> _applyDesktopProxy(int ticket) async {
    final enabled = settings.systemProxyEnabled;
    final ok = enabled ? await _enableProxy(settings.httpPort) : await _restoreProxy();
    if (!ok && ticket == _request) {
      _desktopFailure(enabled
          ? 'Не удалось включить системный прокси Windows'
          : 'Не удалось восстановить системный прокси Windows');
    }
  }

  Future<void> _startDesktopMihomo(ServerNode target) {
    final ticket = ++_request;
    _restartTimer?.cancel();
    _sessionTimer?.cancel();
    _desktopTunActive = false;
    status = TunnelStatus.connecting;
    lastVpnError = null;
    notifyListeners();
    return _enqueueDesktop(() async {
      if (ticket != _request || _desktopClosed) return;
      final wantTun = settings.desktopTunEnabled && isWindowsAdmin;
      final err = await mihomo.start(
        nodes: _desktopNodes(target),
        active: target,
        mode: routingMode,
        settings: settings,
        mixedPort: settings.httpPort,
        enableTun: wantTun,
        onTraffic: (down, up) {
          if (ticket != _request || status != TunnelStatus.connected) return;
          sessionDownBytes += down;
          sessionUpBytes += up;
          liveSpeedNotifier.value = (down, up);
          trafficHistoryNotifier.value = [
            ...trafficHistoryNotifier.value.skip(1),
            (down, up),
          ];
        },
        onUnexpectedExit: (reason) {
          if (ticket == _request) _desktopFailure(reason);
        },
      );
      if (ticket != _request) return;
      if (err != null || !mihomo.isRunning) {
        _desktopFailure(err ?? 'Ядро Mihomo остановлено');
        return;
      }
      await _applyDesktopProxy(ticket);
      if (ticket != _request) return;
      _desktopTunActive = wantTun;
      sessionDownBytes = 0;
      sessionUpBytes = 0;
      liveSpeedNotifier.value = (0, 0);
      trafficHistoryNotifier.value = List.filled(40, (0, 0));
      status = TunnelStatus.connected;
      xrayStatus = XrayProbeStatus(
        socksUp: true,
        httpUp: true,
        apiUp: true,
        label: 'Mihomo ${mihomo.coreVersion} · 127.0.0.1:${settings.httpPort}',
      );
      _startSessionTimer();
      notifyListeners();
      if (ErrorReportService.instance.queuedCount > 0) {
        unawaited(ErrorReportService.instance.flushQueue(httpProxyPort: settings.httpPort));
      }
      if (settings.autoCheckOnConnect) unawaited(checkAllServices());
    });
  }

  Future<void> restartDesktopCore() async {
    final node = activeServer;
    if (isDesktopWindows && !_desktopClosed && status == TunnelStatus.connected &&
        node != null && !node.isDemo) {
      await _startDesktopMihomo(node);
    }
  }

  Future<void> setDesktopSystemProxy(bool enabled) async {
    settings.systemProxyEnabled = enabled;
    _schedulePersist();
    notifyListeners();
    if (isDesktopWindows && status != TunnelStatus.disconnected) {
      final ticket = _request;
      await _enqueueDesktop(() async {
        if (ticket == _request) await _applyDesktopProxy(ticket);
      });
    }
  }

  Future<String?> setDesktopTunMode(bool enabled) async {
    if (enabled && isDesktopWindows && !isWindowsAdmin) {
      return 'needs_admin';
    }
    settings.desktopTunEnabled = enabled;
    _schedulePersist();
    if (isDesktopWindows && status == TunnelStatus.connected) {
      _restartVpnIfRunning();
    }
    notifyListeners();
    return null;
  }

  Future<void> shutdownDesktopCleanly() async {
    if (!isDesktopWindows) return;
    if (!_desktopClosed) {
      _desktopClosed = true;
      _stopSession();
      if (_persistTimer?.isActive ?? false) await _persist();
    }
    await _desktopQueue;
  }

  void _loadDemoData() {
    const gb = 1024 * 1024 * 1024;
    servers = [
      ServerNode(
        id: 'demo_fi',
        name: 'Финляндия · Хельсинки',
        protocol: ProxyProtocol.vless,
        host: 'fi-hel.demo.invalid',
        port: 443,
        rawUri: 'vless://demo@fi-hel.demo.invalid:443?security=reality&flow=xtls-rprx-vision#FI',
        group: 'Nori Demo',
        country: 'FI',
        network: 'tcp',
        security: 'reality',
        sni: 'example.com',
        flow: 'xtls-rprx-vision',
        fingerprint: 'chrome',
        pingMs: 31,
        isDemo: true,
      ),
      ServerNode(
        id: 'demo_nl',
        name: 'Нидерланды · Амстердам',
        protocol: ProxyProtocol.vless,
        host: 'nl-ams.demo.invalid',
        port: 443,
        rawUri: 'vless://demo@nl-ams.demo.invalid:443?security=reality&flow=xtls-rprx-vision#NL',
        group: 'Nori Demo',
        country: 'NL',
        network: 'tcp',
        security: 'reality',
        sni: 'example.com',
        flow: 'xtls-rprx-vision',
        fingerprint: 'chrome',
        pingMs: 42,
        isDemo: true,
      ),
      ServerNode(
        id: 'demo_de',
        name: 'Германия · Франкфурт',
        protocol: ProxyProtocol.vless,
        host: 'de-fra.demo.invalid',
        port: 443,
        rawUri: 'vless://demo@de-fra.demo.invalid:443?security=reality&type=xhttp#DE',
        group: 'Nori Demo',
        country: 'DE',
        network: 'xhttp',
        security: 'reality',
        pingMs: 51,
        isDemo: true,
      ),
      ServerNode(
        id: 'demo_se',
        name: 'Швеция · Стокгольм',
        protocol: ProxyProtocol.trojan,
        host: 'se-sto.demo.invalid',
        port: 443,
        rawUri: 'trojan://demo@se-sto.demo.invalid:443#SE',
        group: 'Nori Demo',
        country: 'SE',
        network: 'grpc',
        security: 'tls',
        pingMs: 64,
        isDemo: true,
      ),
      ServerNode(
        id: 'demo_obh',
        name: 'Обход · Мобильный LTE',
        protocol: ProxyProtocol.vless,
        host: 'ru-bypass.demo.invalid',
        port: 443,
        rawUri: 'vless://demo@ru-bypass.demo.invalid:443?security=reality#RU',
        group: 'Nori Demo',
        country: 'RU',
        network: 'tcp',
        security: 'reality',
        pingMs: 24,
        isDemo: true,
      ),
      ServerNode(
        id: 'demo_jp',
        name: 'Япония · Токио',
        protocol: ProxyProtocol.vmess,
        host: 'jp-tyo.demo.invalid',
        port: 443,
        rawUri: 'vmess://demo',
        group: 'Nori Demo',
        country: 'JP',
        network: 'ws',
        security: 'tls',
        pingMs: 218,
        isDemo: true,
      ),
    ];
    subscriptions = [
      SubscriptionInfo(
        id: 'sub_demo',
        name: 'Nori Demo',
        url: 'https://nori.example/sub/demo',
        updatedAt: DateTime.now(),
        count: servers.length,
        usedBytes: 642 * gb,
        totalBytes: 2048 * gb,
        expireAt: DateTime.now().add(const Duration(days: 24)),
        isDemo: true,
      ),
    ];
    activeServerId = servers.first.id;
    _rebuildCachedConfig();
  }

  /// Populates illustrative sample states for screenshot previews ONLY.
  void loadSampleCheckPreview() {
    checksArePreviewSample = true;
    exitIp = 'демо · NL';
    lastCheckAt = DateTime.now();
    final samples = <String, (ProbeState, int?, int?, String)>{
      'youtube': (ProbeState.ok, 68, 204, '204 · пример (Xray)'),
      'telegram': (ProbeState.ok, 54, 200, '200 · пример (Xray)'),
      'instagram': (ProbeState.ok, 118, 200, '200 · пример (Xray)'),
      'discord': (ProbeState.ok, 91, 200, '200 · пример (Xray)'),
      'chatgpt': (ProbeState.ok, 142, 200, '200 · пример (Xray)'),
      'google': (ProbeState.ok, 46, 204, '204 · пример (Xray)'),
      'x': (ProbeState.slow, 980, 200, '200 · медленно (пример)'),
      'yandex': (ProbeState.ok, 19, 204, '204 · напрямую РФ (пример)'),
    };
    for (final r in serviceResults) {
      final s = samples[r.target.id];
      if (s != null) {
        r.state = s.$1;
        r.latencyMs = s.$2;
        r.statusCode = s.$3;
        r.detail = s.$4;
        r.viaProxy = !r.target.expectDirect;
        r.isDemo = true;
      }
    }
    notifyListeners();
  }

  /// Strict dedup key: only collapses genuinely identical entries (so distinct Reality/CDN
  /// routes sharing the same host/port/UUID/SNI with different name/publicKey/shortId stay visible).
  static String _serverDedupKey(ServerNode s) => [
        s.name.trim().toLowerCase(),
        s.protocol.name,
        s.host.trim().toLowerCase(),
        s.port.toString(),
        s.uuidOrPass.trim(),
        s.network.trim().toLowerCase(),
        s.security.trim().toLowerCase(),
        s.sni.trim().toLowerCase(),
        s.path.trim(),
        s.hostHeader.trim().toLowerCase(),
        s.serviceName.trim(),
        s.flow.trim().toLowerCase(),
        s.publicKey.trim(),
        s.shortId.trim(),
        s.alpn.trim().toLowerCase(),
        s.cipher.trim().toLowerCase(),
      ].join('|');

  /// Removes exact duplicate server entries (preserving measured pingMs & activeServerId).
  /// Returns the number of removed duplicates.
  int _dedupeServers() {
    if (servers.length <= 1) return 0;
    final seen = <String, ServerNode>{};
    final result = <ServerNode>[];
    var removed = 0;
    for (final s in servers) {
      final key = '${s.group}|${_serverDedupKey(s)}';
      final existing = seen[key];
      if (existing == null) {
        seen[key] = s;
        result.add(s);
      } else {
        removed += 1;
        existing.locked = existing.locked || s.locked;
        existing.favorite = existing.favorite || s.favorite;
        if ((existing.pingMs == null || existing.pingMs! <= 0) &&
            s.pingMs != null &&
            s.pingMs! > 0) {
          existing.pingMs = s.pingMs;
        }
        if (activeServerId == s.id) {
          activeServerId = existing.id;
        }
      }
    }
    if (removed > 0) {
      servers = result;
      for (final sub in subscriptions) {
        final cnt = servers.where((x) => x.group == sub.name).length;
        if (cnt > 0) sub.count = cnt;
      }
    }
    return removed;
  }

  /// Eliminates orphaned subscription servers left behind when a subscription card
  /// was deleted in an older build (preserves manually pasted keys in "Вручную").
  int _sweepOrphanServers() {
    if (servers.isEmpty || subscriptions.isNotEmpty) return 0;
    final before = servers.length;
    servers.removeWhere((s) => s.isDemo || s.group.trim().toLowerCase() != 'вручную');
    final removed = before - servers.length;
    if (removed > 0) {
      if (servers.isEmpty || !servers.any((s) => s.id == activeServerId)) {
        activeServerId = servers.isEmpty ? null : servers.first.id;
      }
    }
    return removed;
  }

  Future<void> init() async {
    try {
      final snap = await _storage.loadOrCreate();
      deviceHwid = snap.hwid;
      customXrayJson = snap.customXrayJson;
      if (snap.servers.isNotEmpty) {
        servers = snap.servers;
        subscriptions = snap.subscriptions;
        activeServerId = snap.activeId;
        routingMode = snap.mode;
        settings = snap.settings;
        ErrorReportService.instance.httpProxyPort = settings.httpPort;
        final orphans = _sweepOrphanServers();
        final dupes = _dedupeServers();
        _rebuildCachedConfig();
        if (orphans > 0 || dupes > 0) await _persist();
      } else if (_seedDemo) {
        _loadDemoData();
        await _persist();
      }
    } catch (_) {}
    notifyListeners();
    checkXrayCore();
    refreshIslandPermission();
    refreshDisplayPerf();
    NativeStatusBridge.listenVpnState(_applyNativeSnapshot);
    await syncNativeVpnState();
    unawaited(_autoRefreshStaleSubscriptions());
    NativeStatusBridge.requestNotificationPermission();
  }

  void _applyNativeSnapshot(NativeVpnSnapshot snap) {
    final state = snap.state;
    if (state == 'island_warn') {
      islandWarning = snap.error;
      islandPermissionMissing = true;
      notifyListeners();
      return;
    }
    if (state == 'connecting') {
      lastVpnError = null;
      islandWarning = null;
      status = TunnelStatus.connecting;
      if (snap.nodeId.isNotEmpty && servers.any((s) => s.id == snap.nodeId)) {
        activeServerId = snap.nodeId;
        _rebuildCachedConfig();
      }
      notifyListeners();
      return;
    }
    if (snap.running || state == 'connected') {
      final wasConnected = status == TunnelStatus.connected;
      lastVpnError = null;
      status = TunnelStatus.connected;
      if (snap.nodeId.isNotEmpty && servers.any((s) => s.id == snap.nodeId)) {
        activeServerId = snap.nodeId;
        _rebuildCachedConfig();
      }
      if (activeServerId != null) {
        autoSelect.recordConnectSuccess(activeServerId!);
      }
      final elapsed = snap.startedAtMs > 0
          ? Duration(
              milliseconds: (DateTime.now().millisecondsSinceEpoch - snap.startedAtMs)
                  .clamp(0, 86400 * 365 * 1000),
            )
          : sessionDuration;
      if (!wasConnected || (elapsed - sessionDuration).abs() >= const Duration(seconds: 2)) {
        _startSessionTimer(initial: elapsed);
      }
      notifyListeners();
      if (!wasConnected) {
        refreshIslandPermission();
        checkXrayCore().then((_) {
          if (ErrorReportService.instance.queuedCount > 0) {
            unawaited(
              ErrorReportService.instance.flushQueue(httpProxyPort: settings.httpPort),
            );
          }
          if (settings.autoCheckOnConnect) checkAllServices();
        });
      }
      return;
    }
    // Disconnected or error from native service
    final node = activeServer;
    final isDemoRunning = status == TunnelStatus.connected && node != null && node.isDemo;
    if (!isDemoRunning) {
      _sessionTimer?.cancel();
      sessionDuration = Duration.zero;
      sessionDurationNotifier.value = Duration.zero;
      status = TunnelStatus.disconnected;
      if (state == 'error' && snap.error != null && snap.error!.isNotEmpty) {
        if (node != null) autoSelect.recordFailure(node.id);
        lastVpnError = activeServer?.locked == true ? 'Ошибка подключения к защищённому профилю' : snap.error;
        _emitError('xray', 'Сбой туннеля Xray', lastVpnError!);
      }
      _alignAfterDisconnect();
      checkXrayCore();
      notifyListeners();
    }
  }

  bool _autoRefreshing = false;

  /// Silently refreshes subscriptions whose provider update interval has elapsed.
  Future<void> _autoRefreshStaleSubscriptions() async {
    if (_autoRefreshing || !settings.autoUpdateSubs || isImporting) return;
    final now = DateTime.now();
    final stale = subscriptions.where((s) {
      if (s.isDemo) return false;
      final u = s.url.trim();
      if (!u.startsWith('https://') && !u.startsWith('http://')) return false;
      final age = now.difference(s.updatedAt);
      return age.inHours >= s.updateIntervalHours.clamp(1, 168);
    }).toList();
    if (stale.isEmpty) return;
    _autoRefreshing = true;
    try {
      for (final sub in stale) {
        try {
          await refreshSubscription(sub);
        } catch (_) {}
      }
    } finally {
      _autoRefreshing = false;
    }
  }

  /// Syncs the session clock and status after returning from the background.
  Future<void> syncNativeVpnState() async {
    if (!NativeStatusBridge.supportsVpn) return;
    final ticket = _request;
    final snap = await NativeStatusBridge.getVpnState();
    if (snap == null || ticket != _request) return;
    if (NativeStatusBridge.isIOS) {
      _applyNativeSnapshot(snap);
      return;
    }
    if (snap.running || snap.state == 'connected' || snap.state == 'connecting') {
      _applyNativeSnapshot(snap);
    } else if (status != TunnelStatus.disconnected) {
      final node = activeServer;
      if (node == null || !node.isDemo) {
        _sessionTimer?.cancel();
        sessionDuration = Duration.zero;
        sessionDurationNotifier.value = Duration.zero;
        status = TunnelStatus.disconnected;
        notifyListeners();
      }
    }
  }

  Future<void> refreshDisplayPerf() async {
    if (!NativeStatusBridge.isSupported) return;
    final perf = await NativeStatusBridge.getDisplayPerfInfo();
    if (perf == null) return;
    if (perf.isPowerSaveMode != isPowerSaveMode ||
        (perf.refreshRate - refreshRateHz).abs() > 1 ||
        (perf.maxRefreshRate - maxRefreshRateHz).abs() > 1) {
      isPowerSaveMode = perf.isPowerSaveMode;
      refreshRateHz = perf.refreshRate;
      maxRefreshRateHz = perf.maxRefreshRate;
      notifyListeners();
    }
  }

  Future<void> refreshIslandPermission() async {
    if (!NativeStatusBridge.isSupported) return;
    final st = await NativeStatusBridge.getIslandStatus();
    if (st == null) return;
    if (st.supportsNative != islandSupportsNative ||
        st.canPostPromoted != islandCanPostPromoted ||
        islandPermissionMissing) {
      islandPermissionMissing = false;
      islandSupportsNative = st.supportsNative;
      islandCanPostPromoted = st.canPostPromoted;
      notifyListeners();
    }
  }

  void _startSessionTimer({Duration initial = Duration.zero}) {
    sessionDuration = initial;
    sessionDurationNotifier.value = initial;
    _sessionTimer?.cancel();
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      sessionDuration += const Duration(seconds: 1);
      // Zero full-app rebuilds — updates ONLY the timer Text widget!
      sessionDurationNotifier.value = sessionDuration;
    });
  }

  Future<void> _persist({bool strict = false}) async {
    _persistTimer?.cancel();
    try {
      await _storage.save(
        servers: servers,
        subscriptions: subscriptions,
        activeId: activeServerId,
        mode: routingMode,
        settings: settings,
      );
    } catch (_) {
      if (strict) rethrow;
    }
  }

  /// Debounces JSON serialization & disk writes off the tap frame for instant UI feedback.
  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 180), () {
      _persist();
    });
  }

  void _haptic() {
    if (settings.haptics) HapticFeedback.lightImpact();
  }

  XrayCoreClient get _core => XrayCoreClient(
        socksPort: settings.socksPort,
        httpPort: settings.httpPort,
        apiPort: settings.apiPort,
      );

  Future<XrayProbeStatus> _probeCore() async =>
      NativeStatusBridge.isIOS ? _iosStatus : _core.probe();

  XrayProbeStatus get _iosStatus {
    final running = status == TunnelStatus.connected;
    return XrayProbeStatus(
      packetTunnel: running,
      socksUp: false, httpUp: false, apiUp: false,
      label: running ? 'Xray · туннель iOS активен' : 'Туннель iOS отключён',
    );
  }

  Future<String> checkXrayCore() async {
    checkingCore = true;
    notifyListeners();
    xrayStatus = await _probeCore();
    checkingCore = false;
    notifyListeners();
    return xrayStatus.label;
  }

  /// Picks the best reachable server using [AutoSelectEngine] (EWMA latency,
  /// failure penalties, 45ms hysteresis, favorite bonus, and bypass fallback).
  ServerNode? pickFastestNode({Set<String> excludeIds = const {}}) {
    return autoSelect.pickBest(
      visibleServers,
      currentId: activeServerId,
      excludeIds: excludeIds,
    );
  }

  /// Enables auto-pick and immediately measures/selects the fastest reachable server.
  Future<void> enableAutoPickAndSelect() async {
    settings.autoPickFastest = true;
    final hasFreshPrimary = _lastPingAt != null &&
        DateTime.now().difference(_lastPingAt!) < const Duration(minutes: 10) &&
        visibleServers.any(
          (s) =>
              !AutoSelectEngine.isBypassNode(s) &&
              s.pingMs != null &&
              s.pingMs! > 0 &&
              s.pingMs! < 5000,
        );
    if (!hasFreshPrimary && status == TunnelStatus.disconnected && visibleServers.isNotEmpty) {
      notifyListeners();
      await pingAll();
      return;
    }
    final best = pickFastestNode();
    if (best != null && best.id != activeServerId) {
      activeServerId = best.id;
    }
    _rebuildCachedConfig();
    _restartVpnIfRunning();
    _schedulePersist();
    notifyListeners();
  }

  void selectServer(String id) {
    final node = servers.where((s) => s.id == id).firstOrNull;
    if (node == null) return;
    selectedSubscriptionId = subscriptions.where((s) => s.name == node.group).firstOrNull?.id;
    _invalidateScope();
    activeServerId = id;
    // Remember manual user choice — stop auto-picking fastest on next connect
    settings.autoPickFastest = false;
    _rebuildCachedConfig();
    _haptic();
    _schedulePersist();
    if (isDesktopWindows && status == TunnelStatus.connected && mihomo.isRunning) {
      final ticket = _request;
      unawaited(_enqueueDesktop(() async {
        if (ticket != _request || activeServerId != id) return;
        final applied = await mihomo.switchProxy(MihomoConfigBuilder.proxyNameFor(node));
        // A newly imported node or another subscription is not in the live group.
        if (!applied && ticket == _request && activeServerId == id) {
          unawaited(_reloadDesktopMihomo(node));
        }
      }));
    } else if (isDesktopWindows && status == TunnelStatus.connecting && !node.isDemo) {
      unawaited(_startDesktopMihomo(node));
    } else {
      _restartVpnIfRunning();
    }
    notifyListeners();
  }

  void setRoutingMode(RoutingMode mode) {
    if (routingMode == mode) return;
    routingMode = mode;
    _rebuildCachedConfig();
    _haptic();
    _schedulePersist();
    if (isDesktopWindows && status == TunnelStatus.connecting && activeServer != null) {
      unawaited(_startDesktopMihomo(activeServer!));
    } else {
      _scheduleRestartVpn();
    }
    notifyListeners();
  }

  bool get canAttemptConnection => kIsWeb || NativeStatusBridge.supportsVpn || isDesktopWindows;

  // The live tunnel may point to a different group while browsing. Once
  // disconnected, align the connection button and cached JSON with the view.
  void _alignAfterDisconnect() {
    final sub = primarySub;
    if (sub == null || activeServer?.group == sub.name) return;
    final next = visibleServers.firstOrNull;
    if (next == null) return;
    activeServerId = next.id;
    _rebuildCachedConfig();
    _schedulePersist();
  }

  void _stopSession() {
    _request++;
    _sessionTimer?.cancel();
    _connectTimer?.cancel();
    _restartTimer?.cancel();
    sessionDuration = Duration.zero;
    sessionDurationNotifier.value = Duration.zero;
    status = TunnelStatus.disconnected;
    _alignAfterDisconnect();
    if (NativeStatusBridge.isIOS) xrayStatus = _iosStatus;
    if (isDesktopWindows) {
      liveSpeedNotifier.value = (0, 0);
      _desktopTunActive = false;
      unawaited(_enqueueDesktop(() async {
        try {
          if (!await _restoreProxy() && !_desktopClosed) {
            lastVpnError = 'Не удалось восстановить системный прокси Windows';
            notifyListeners();
          }
        } finally {
          await mihomo.stop();
        }
      }));
      xrayStatus = XrayProbeStatus(
        socksUp: false,
        httpUp: false,
        apiUp: false,
        label: 'Mihomo остановлен',
      );
    }
    if (NativeStatusBridge.supportsVpn) {
      unawaited(NativeStatusBridge.stopVpn());
    }
  }

  int _request = 0;

  Future<void> _startNative(
    ServerNode target,
    String configJson, {
    bool allowAutoFailover = true,
  }) async {
    final ticket = ++_request;
    if (NativeStatusBridge.isIOS && status != TunnelStatus.connecting) {
      _sessionTimer?.cancel();
      status = TunnelStatus.connecting;
      xrayStatus = _iosStatus;
      notifyListeners();
    }
    String result;
    try {
      result = await NativeStatusBridge.startVpn(
        configJson: NativeStatusBridge.isIOS
            ? XrayConfigBuilder.forPacketTunnel(configJson, custom: hasCustomXray)
            : configJson,
        country: target.country,
        nodeName: target.name,
        nodeId: target.id,
        dnsServer: settings.dnsServer,
        socksPort: settings.socksPort,
        startedAtMs: DateTime.now().millisecondsSinceEpoch - sessionDuration.inMilliseconds,
        islandEnabled: true,
        tunMode: settings.tunMode,
        disallowedApps: settings.disallowedApps,
      );
    } catch (_) {
      result = 'error:Проверьте конфигурацию Xray';
    }
    if (ticket != _request || !result.startsWith('error:')) return;
    autoSelect.recordFailure(target.id);
    // Automatic 1-shot failover to the next healthy node when autoPickFastest is active.
    if (allowAutoFailover && settings.autoPickFastest && !hasCustomXray) {
      final backup = pickFastestNode(excludeIds: {target.id});
      if (backup != null && !backup.isDemo) {
        activeServerId = backup.id;
        _rebuildCachedConfig();
        _schedulePersist();
        notifyListeners();
        await _startNative(
          backup,
          cachedXrayJson ?? generateXrayJson(pretty: false),
          allowAutoFailover: false,
        );
        return;
      }
    }
    _stopSession();
    final message = target.locked ? 'Не удалось подключить защищённый профиль' : result.substring(6);
    lastVpnError = message;
    _emitError('xray', 'Не удалось запустить VPN', message);
    notifyListeners();
  }

  void toggleConnect() {
    _toggleConnectAsync();
  }

  Future<void> _toggleConnectAsync() async {
    if (_desktopClosed) return;
    _haptic();
    _connectTimer?.cancel();
    lastVpnError = null;
    if (status == TunnelStatus.connected || status == TunnelStatus.connecting) {
      _stopSession();
      notifyListeners();
      return;
    }
    var node = activeServer;
    if (node == null) return;
    final scoped = visibleServers;
    if (scoped.isEmpty) {
      lastVpnError = 'В выбранном профиле нет серверов';
      notifyListeners();
      return;
    }
    if (!scoped.any((s) => s.id == node!.id)) {
      node = scoped.first;
      activeServerId = node.id;
      _rebuildCachedConfig();
    }

    if (!canAttemptConnection || (!kIsWeb && node.isDemo)) {
      lastVpnError = !canAttemptConnection
          ? 'В этой сборке VPN недоступен. Трафик не защищён.'
          : 'Добавьте подписку для подключения к VPN.';
      notifyListeners();
      return;
    }

    // Fast-connect: reuse fresh pings (<10 min) OR stream-probe with early pick
    // so we connect within ~0.5–1.5s without waiting for dead servers to time out!
    final attempt = ++_request;
    final prevId = activeServerId;
    final profileId = primarySub?.id;
    var target = node;
    if (settings.autoPickFastest) {
      final hasFreshPing = !isPingingAll &&
          _lastPingAt != null &&
          DateTime.now().difference(_lastPingAt!) < const Duration(minutes: 10) &&
          scoped.any(
            (s) =>
                !AutoSelectEngine.isBypassNode(s) &&
                s.pingMs != null &&
                s.pingMs! > 0 &&
                s.pingMs! < 5000,
          );
      if (isPingingAll) {
        status = TunnelStatus.connecting;
        notifyListeners();
        final deadline = DateTime.now().add(const Duration(seconds: 6));
        while (isPingingAll && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (attempt != _request || status != TunnelStatus.connecting) return;
          if (pickFastestNode() != null && pingCompleted >= (pingTotal < 3 ? pingTotal : 3)) {
            break;
          }
        }
      } else if (!hasFreshPing &&
          NativeStatusBridge.supportsVpn &&
          !node.isDemo &&
          scoped.length > 1) {
        status = TunnelStatus.connecting;
        notifyListeners();
        final earlyGate = Completer<void>();
        final probeDone = pingAll(
          timeoutMs: 3000,
          onFastCandidateReady: () {
            if (!earlyGate.isCompleted) earlyGate.complete();
          },
        );
        await Future.any<void>([
          probeDone,
          earlyGate.future,
          Future<void>.delayed(const Duration(seconds: 6)),
        ]);
        // Abort cleanly if user pressed disconnect while probing
        if (attempt != _request || status != TunnelStatus.connecting) return;
      }
      if (profileId != primarySub?.id) {
        status = TunnelStatus.disconnected;
        _alignAfterDisconnect();
        notifyListeners();
        return;
      }
      final best = pickFastestNode();
      // iOS uses TCP timing only. UDP-only servers may have no sample.
      if (best != null) {
        activeServerId = best.id;
        target = best;
        if (best.id != prevId) {
          _rebuildCachedConfig();
          _schedulePersist();
        }
      } else if (NativeStatusBridge.isSupported &&
          !node.isDemo &&
          scoped.length > 1) {
        status = TunnelStatus.disconnected;
        lastVpnError =
            'Ни один сервер не отвечает (н/д). Проверь сеть или выбери локацию вручную.';
        notifyListeners();
        return;
      }
    }
    final configJson = (prevId == activeServerId && cachedXrayJson != null)
        ? cachedXrayJson!
        : generateXrayJson(pretty: false);

    if (isDesktopWindows && !target.isDemo) {
      unawaited(_startDesktopMihomo(target));
      return;
    }

    // A native session becomes connected only on confirmation from the OS.
    if (NativeStatusBridge.supportsVpn && !target.isDemo) {
      status = TunnelStatus.connecting;
      notifyListeners();
      _startNative(target, configJson);
      return;
    }

    // Only the web preview may simulate a session.
    if (!kIsWeb) {
      status = TunnelStatus.disconnected;
      lastVpnError = 'Демо-сервер: добавьте подписку через «+» для реального VPN';
      notifyListeners();
      return;
    }
    status = TunnelStatus.connecting;
    notifyListeners();
    final delay = settings.tcpFastOpen ? 260 : 520;
    _connectTimer = Timer(Duration(milliseconds: delay), () {
      status = TunnelStatus.connected;
      _startSessionTimer();
      notifyListeners();
      if (settings.autoCheckOnConnect && xrayStatus.isReady) {
        checkAllServices();
      }
    });
  }

  /// Runs real HTTP reachability checks against YouTube, Telegram, Instagram,
  /// Discord, ChatGPT, Google, X, and Yandex (direct RU).
  Future<void> checkAllServices() async {
    if (isCheckingServices) return;
    isCheckingServices = true;
    checksArePreviewSample = false;
    xrayStatus = await _probeCore();
    final proxyPort = xrayStatus.httpUp ? settings.httpPort : null;

    for (final r in serviceResults) {
      r.state = ProbeState.checking;
      r.detail = xrayStatus.isReady ? 'Проверка через Xray...' : 'Прямая проверка...';
      r.isDemo = false;
    }
    notifyListeners();

    try {
      final ipFuture = ServiceChecker.fetchExitIp(httpProxyPort: proxyPort);
      var lastUiTick = DateTime.now();
      await Future.wait(
        List.generate(serviceResults.length, (i) async {
          final target = serviceResults[i].target;
          final useProxy = target.expectDirect ? null : proxyPort;
          serviceResults[i] = await ServiceChecker.checkOne(
            target,
            httpProxyPort: useProxy,
          );
          final now = DateTime.now();
          if (now.difference(lastUiTick) >= const Duration(milliseconds: 160)) {
            lastUiTick = now;
            notifyListeners();
          }
        }),
      );
      exitIp = await ipFuture;
      lastCheckAt = DateTime.now();
    } finally {
      isCheckingServices = false;
      notifyListeners();
    }
  }

  Future<void> checkSingleService(String id) async {
    final idx = serviceResults.indexWhere((r) => r.target.id == id);
    if (idx < 0) return;
    checksArePreviewSample = false;
    final proxyPort = xrayStatus.httpUp ? settings.httpPort : null;
    final target = serviceResults[idx].target;
    serviceResults[idx].state = ProbeState.checking;
    serviceResults[idx].detail = 'Проверка...';
    serviceResults[idx].isDemo = false;
    notifyListeners();
    serviceResults[idx] = await ServiceChecker.checkOne(
      target,
      httpProxyPort: target.expectDirect ? null : proxyPort,
    );
    lastCheckAt = DateTime.now();
    notifyListeners();
  }

  void toggleFavorite(ServerNode node) {
    node.favorite = !node.favorite;
    _haptic();
    _schedulePersist();
    notifyListeners();
  }

  // Refresh regenerates IDs. Only compare nodes from the same subscription.
  static void restoreFavorites(Iterable<ServerNode> previous, Iterable<ServerNode> updated) {
    Object endpoint(ServerNode s) =>
        (s.protocol, s.host.toLowerCase(), s.port, s.name, s.network, s.path, s.sni);
    final favorites = previous.where((s) => s.favorite).map(endpoint).toSet();
    for (final node in updated) {
      node.favorite = favorites.contains(endpoint(node));
    }
  }

  List<ServerNode> get personalProfiles =>
      servers.where((node) => node.group == 'Вручную').toList();

  static ServerNode _protect(ServerNode node, {String? title, int? number}) {
    final fallback = number == null ? 'Личный конфиг' : 'Локация $number';
    final alias = (title??'').trim();
    final display = alias.isNotEmpty ? alias :
        (node.name.contains(node.host) || node.name.contains('://') ||
        (node.uuidOrPass.isNotEmpty && node.name.contains(node.uuidOrPass)))
        ? fallback : node.name;
    return ServerNode.fromJson({...node.toJson(), 'locked': true, 'name': display});
  }

  Future<String> importInput(
    String raw, {
    String? customName,
    bool allowCustomKeys = false,
    bool locked = false,
    SubscriptionInfo? refreshOf,
  }) async {
    final text = raw.trim();
    if (text.isEmpty) {
      return allowCustomKeys
          ? 'Вставьте ссылку https://, ключ vless:// или Xray JSON'
          : 'Вставьте ссылку подписки (начинается с https://)';
    }
    if (!allowCustomKeys &&
        !NoriCryptoLink.isSupportedImportTarget(text)) {
      return 'Вставьте ссылку подписки https:// или ключ VPN';
    }
    isImporting = true;
    notifyListeners();
    try {
      final known = subscriptions.where((s) => s.url == text).firstOrNull;
      locked = locked || known?.locked == true;
      if (locked) {
        await DeviceVault.secret('storage');
        customName = known?.name ?? customName;
        if (NoriCryptoLink.isSubscriptionUrl(text)) {
          final base = (customName ?? '').trim().isEmpty ? 'Защищённая подписка' : customName!.trim();
          customName = base;
          var n = 2;
          while (customName == 'Вручную' || subscriptions.any((s) => s.name == customName && s.url != text)) {
            customName = '$base · ${n++}';
          }
        }
      }
      if (NoriCryptoLink.isSubscriptionUrl(text)) {
        final hasCustomName = customName?.trim().isNotEmpty ?? false;
        final groupName = hasCustomName
            ? customName!.trim()
            : (Uri.tryParse(text)?.host ?? 'Nori');
        final res = await SubscriptionService.fetch(
          text,
          group: groupName,
          hwid: deviceHwid,
          sendHwid: settings.sendHwid,
          preferGroup: hasCustomName,
          httpProxyPort: settings.httpPort,
        );
        if (refreshOf != null && !subscriptions.contains(refreshOf)) {
          return 'Подписка уже обновлена или удалена';
        }
        final current = subscriptions.where((s) => s.url.trim() == text).firstOrNull;
        locked = locked || current?.locked == true;
        final previousActive = activeServer;
        final originalName = hasCustomName
            ? customName!.trim()
            : (res.profileTitle ?? groupName);
        if (res.nodes.isEmpty) {
          return 'Подписка загружена, но серверы (Xray JSON / VLESS / VMess / Trojan / SS / HY2) не найдены';
        }
        // Older snapshots use the group title as a foreign key. Keep it
        // unique even for different URLs returning the same profile-title.
        final base = originalName.trim().isEmpty ? groupName : originalName.trim();
        var resolvedName = base;
        var suffix = 2;
        while (resolvedName.toLowerCase() == 'вручную' ||
            subscriptions.any((sub) => sub.url != text &&
                sub.name.toLowerCase() == resolvedName.toLowerCase())) {
          resolvedName = '$base · ${suffix++}';
        }
        final oldGroupNames = {if (current != null) current.name};
        final previous = {
          for (final node in servers.where((s) => oldGroupNames.contains(s.group)))
            _serverDedupKey(node): node,
        };
        final nodes = <ServerNode>[];
        for (final item in res.nodes) {
          final node = locked ? _protect(item, number: nodes.length+1) : item;
          final old = previous[_serverDedupKey(node)];
          nodes.add(ServerNode.fromJson({
            ...node.toJson(), 'group': resolvedName,
            if (old != null) 'id': old.id,
            if (old != null) 'pingMs': old.pingMs,
          }));
        }
        restoreFavorites(
          servers.where((s) => oldGroupNames.contains(s.group)),
          nodes,
        );
        servers.removeWhere(
          (s) => s.isDemo || oldGroupNames.contains(s.group),
        );
        servers.addAll(nodes);
        _dedupeServers();
        final position = current == null ? 0 : subscriptions.indexOf(current);
        subscriptions.removeWhere((s) => s.isDemo || s.url.trim() == text);
        final finalCount = servers.where((s) => s.group == resolvedName).length;
        final newSubId = current?.id ?? 'sub_${DateTime.now().microsecondsSinceEpoch}';
        subscriptions.insert(
          position.clamp(0, subscriptions.length),
          SubscriptionInfo(
            id: newSubId,
            name: resolvedName,
            url: text,
            locked: locked,
            updatedAt: DateTime.now(),
            count: finalCount > 0 ? finalCount : res.nodes.length,
            usedBytes: res.usedBytes,
            totalBytes: res.totalBytes,
            expireAt: res.expireAt,
            announce: locked ? '' : res.announce,
            updateIntervalHours: res.updateIntervalHours,
          ),
        );
        final replacesActive = previousActive == null || previousActive.isDemo ||
            oldGroupNames.contains(previousActive.group);
        if (refreshOf == null) selectedSubscriptionId = newSubId;
        if ((refreshOf == null && status == TunnelStatus.disconnected) || replacesActive) {
          final kept = servers.where((node) =>
              node.id == previousActive?.id && node.group == resolvedName).firstOrNull;
          activeServerId = kept?.id ?? nodes.first.id;
        }
        if (primarySub?.id == newSubId) _invalidateScope();
        _rebuildCachedConfig();
        await _persist(strict: locked);
        return 'Импортировано локаций: ${finalCount > 0 ? finalCount : res.nodes.length}';
      } else {
        // Always tag manual raw-link imports as "Вручную" so orphan cleanup never drops them.
        final parsed = LinkParser.parseMany(text, group: 'Вручную');
        if (parsed.isEmpty) {
          return 'Формат не распознан. Поддерживаются Xray JSON, vless, vmess, trojan, ss, hy2.';
        }
        final beforeCount = servers.length;
        if (locked && parsed.length != 1) return 'Нужен один профиль';
        servers.insertAll(0, locked ? [_protect(parsed.single,title:customName)] : parsed);
        _dedupeServers();
        final added = servers.length - beforeCount;
        if (status == TunnelStatus.disconnected) {
          selectedSubscriptionId = null;
          _invalidateScope();
          activeServerId = servers.first.id;
          settings.autoPickFastest = false;
        }
        _rebuildCachedConfig();
        await _persist(strict: locked);
        return added > 0
            ? 'Добавлено локаций: $added'
            : 'Эти локации уже добавлены (дубликаты пропущены)';
      }
    } catch (e, st) {
      if (locked) return 'Не удалось импортировать защищённый профиль';
      _emitError('subscription', 'Ошибка загрузки подписки', e, st);
      return 'Ошибка импорта: $e';
    } finally {
      isImporting = false;
      notifyListeners();
    }
  }

  Future<String> refreshSubscription(SubscriptionInfo sub) async {
    if (sub.isDemo) {
      return 'Это демо-подписка — добавьте свою ссылку подписки';
    }
    return importInput(sub.url, customName: sub.name, locked: sub.locked, refreshOf: sub);
  }

  void deleteServer(String id) {
    if (activeServer?.id == id && status != TunnelStatus.disconnected) {
      _stopSession();
    }
    final group = activeServer?.group;
    servers.removeWhere((s) => s.id == id);
    _invalidateScope();
    if (activeServerId == id) {
      final next = servers.where((node) => node.group == group).firstOrNull ?? servers.firstOrNull;
      activeServerId = next?.id;
      selectedSubscriptionId = subscriptions.where((s) => s.name == next?.group).firstOrNull?.id;
    }
    for (final sub in subscriptions) {
      sub.count = servers.where((x) => x.group == sub.name).length;
    }
    _rebuildCachedConfig();
    _persist();
    notifyListeners();
  }

  Future<void> clearPersonalProfiles() async {
    final wasPersonal = activeServer?.group == 'Вручную';
    if (wasPersonal && status != TunnelStatus.disconnected) _stopSession();
    servers.removeWhere((s) => s.group == 'Вручную');
    if (wasPersonal) {
      selectedSubscriptionId = subscriptions.firstOrNull?.id;
      activeServerId = servers.where((s) => s.group == primarySub?.name).firstOrNull?.id;
    }
    _invalidateScope();
    lastVpnError = null;
    _rebuildCachedConfig();
    await _persist();
    notifyListeners();
  }

  /// Removes a subscription and all of its server nodes cleanly (including orphaned
  /// nodes from older versions whose group differed from the subscription's current title).
  /// Preserves manually pasted keys ("Вручную") and stops VPN if the active node is removed.
  Future<void> deleteSubscription(SubscriptionInfo sub) async {
    if (!subscriptions.any((s) => s.id == sub.id)) return;
    if (selectedSubscriptionId == sub.id) selectedSubscriptionId = null;
    _invalidateScope();
    subscriptions.removeWhere((x) => x.id == sub.id);
    final remainingNames = subscriptions.map((x) => x.name).toSet();
    final removedIds = servers.where((node) =>
        node.group != 'Вручную' && !remainingNames.contains(node.group))
        .map((node) => node.id).toSet();

    final activeRemoved = activeServerId != null && removedIds.contains(activeServerId);
    servers.removeWhere((s) => removedIds.contains(s.id));
    if (subscriptions.isEmpty && servers.every((s) => s.isDemo)) {
      servers.clear();
    }
    if (activeRemoved || servers.isEmpty || !servers.any((s) => s.id == activeServerId)) {
      if (status != TunnelStatus.disconnected) {
        _stopSession();
      }
      final next = servers.where((node) => node.group == primarySub?.name).firstOrNull ?? servers.firstOrNull;
      activeServerId = next?.id;
      selectedSubscriptionId = subscriptions.where((s) => s.name == next?.group).firstOrNull?.id;
      lastVpnError = null;
    }
    _rebuildCachedConfig();
    await _persist();
    notifyListeners();
  }

  Future<void> pingOne(ServerNode node, {bool notify = true, bool save = true}) async {
    if (_pingingNodeIds.contains(node.id)) return;
    _pingingNodeIds.add(node.id);
    node.pingMs = null;
    if (notify) notifyListeners();
    try {
      if (node.isDemo) {
        await Future<void>.delayed(const Duration(milliseconds: 360));
        node.pingMs = 24 + (node.hashCode.abs() % 64);
        autoSelect.recordPing(node.id, node.pingMs!);
        return;
      }
      if (NativeStatusBridge.isSupported) {
        final res = await NativeStatusBridge.urlTestNodes(
          [
            {
              'id': node.id,
              'outboundJson': XrayConfigBuilder.buildOutboundJson(node, settings),
            },
          ],
          timeoutMs: 3500,
        );
        if (res != null && res.containsKey(node.id)) {
          node.pingMs = res[node.id];
        } else {
          node.pingMs = await PingService.tcpPing(node.host, node.port);
        }
      } else if (isDesktopWindows && mihomo.isRunning) {
        node.pingMs = await mihomo.testProxyDelay(MihomoConfigBuilder.proxyNameFor(node), timeoutMs: 3500);
      } else {
        node.pingMs = await PingService.tcpPing(node.host, node.port);
      }
      if (node.pingMs != null) {
        autoSelect.recordPing(node.id, node.pingMs!);
      }
      if (save) await _persist();
    } finally {
      _pingingNodeIds.remove(node.id);
      if (notify) notifyListeners();
    }
  }

  /// FlClashX/Mihomo-style unified-delay streaming URL-test:
  /// - Android: single-inbound libxray.so persistent-socket unified delay, streaming
  ///   individual node RTTs live as soon as each responds (100–300 ms).
  /// - iOS/fallback: DNS-pre-resolved bounded-concurrency TCP ping pool with live callbacks.
  /// - Fires [onFastCandidateReady] early once a low-latency primary node responds so
  ///   fast-connect starts in ~0.5–1.5s without waiting for dead servers to time out.
  Future<void> pingAll({
    int timeoutMs = 3500,
    VoidCallback? onFastCandidateReady,
  }) async {
    final target = visibleServers;
    if (isPingingAll || target.isEmpty) return;

    final revision = _scopeRevision;
    final runId = ++_pingRunSeq;
    final byId = {for (final n in target) n.id: n};
    final startedAt = DateTime.now();
    var fastNotified = false;
    var fastPrimaryHits = 0;

    isPingingAll = true;
    pingTotal = target.length;
    pingCompleted = 0;
    _pingingNodeIds
      ..clear()
      ..addAll(byId.keys);
    for (final node in target) {
      node.pingMs = null;
    }
    notifyListeners();

    var lastUiTick = DateTime.fromMillisecondsSinceEpoch(0);
    Timer? flushTimer;
    void scheduleUiFlush({bool immediate = false}) {
      if (runId != _pingRunSeq || revision != _scopeRevision) return;
      final now = DateTime.now();
      if (immediate || now.difference(lastUiTick) >= const Duration(milliseconds: 55)) {
        flushTimer?.cancel();
        flushTimer = null;
        lastUiTick = now;
        notifyListeners();
      } else {
        flushTimer ??= Timer(const Duration(milliseconds: 55), () {
          flushTimer = null;
          if (runId == _pingRunSeq && revision == _scopeRevision) {
            lastUiTick = DateTime.now();
            notifyListeners();
          }
        });
      }
    }

    void recordScore(String id, int ms) {
      if (runId != _pingRunSeq || revision != _scopeRevision) return;
      final node = byId[id];
      if (node == null) return;
      node.pingMs = ms;
      autoSelect.recordPing(id, ms);
      if (_pingingNodeIds.remove(id)) {
        pingCompleted++;
      }
      if (!fastNotified && onFastCandidateReady != null && ms > 0 && ms < 5000) {
        if (!AutoSelectEngine.isBypassNode(node) && ms < 180) {
          fastPrimaryHits++;
        }
        final minSample = target.length < 3 ? target.length : 3;
        final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
        if ((fastPrimaryHits >= 1 && pingCompleted >= minSample) ||
            (fastPrimaryHits >= 2) ||
            (elapsed >= 1300 && pickFastestNode() != null)) {
          fastNotified = true;
          onFastCandidateReady();
        }
      }
      scheduleUiFlush(immediate: _pingingNodeIds.isEmpty);
    }

    try {
      final realNodes = target.where((s) => !s.isDemo).toList();
      final demoNodes = target.where((s) => s.isDemo).toList();
      Map<String, int>? xrayResults;

      if (isDesktopWindows && mihomo.isRunning && realNodes.isNotEmpty) {
        await Future.wait(realNodes.map((node) async {
          if (runId != _pingRunSeq || revision != _scopeRevision) return;
          final d = await mihomo.testProxyDelay(
            MihomoConfigBuilder.proxyNameFor(node),
            timeoutMs: timeoutMs,
          );
          recordScore(node.id, d ?? -1);
        }));
        xrayResults = const {};
      } else if (NativeStatusBridge.isSupported && realNodes.isNotEmpty) {
        final payload = realNodes
            .map((s) => {
                  'id': s.id,
                  'outboundJson': XrayConfigBuilder.buildOutboundJson(s, settings),
                })
            .toList();
        xrayResults = await NativeStatusBridge.urlTestNodes(
          payload,
          timeoutMs: timeoutMs,
          runId: runId,
          onProgress: recordScore,
        );
      }

      if (runId != _pingRunSeq || revision != _scopeRevision) return;

      if (xrayResults != null) {
        for (final node in realNodes) {
          if (_pingingNodeIds.contains(node.id)) {
            recordScore(node.id, xrayResults[node.id] ?? -1);
          }
        }
        for (final node in demoNodes) {
          recordScore(node.id, 24 + (node.hashCode.abs() % 64));
        }
      } else {
        if (realNodes.isNotEmpty) {
          await PingService.tcpPingBatch(
            realNodes.map((n) => (id: n.id, host: n.host, port: n.port)).toList(),
            timeout: Duration(milliseconds: timeoutMs.clamp(1200, 3500)),
            concurrency: 12,
            isCancelled: () => runId != _pingRunSeq || revision != _scopeRevision,
            onResult: recordScore,
          );
        }
        if (demoNodes.isNotEmpty) {
          await Future.wait(demoNodes.map((node) async {
            await Future<void>.delayed(
              Duration(milliseconds: 90 + (node.hashCode.abs() % 180)),
            );
            recordScore(node.id, 24 + (node.hashCode.abs() % 64));
          }));
        }
      }

      if (runId != _pingRunSeq || revision != _scopeRevision) return;
      _lastPingAt = DateTime.now();
      if (settings.autoPickFastest && status == TunnelStatus.disconnected) {
        final best = pickFastestNode();
        if (best != null && best.id != activeServerId) {
          activeServerId = best.id;
          _rebuildCachedConfig();
        }
      }
      await _persist();
    } finally {
      flushTimer?.cancel();
      if (runId == _pingRunSeq) {
        isPingingAll = false;
        pingTotal = 0;
        pingCompleted = 0;
        _pingingNodeIds.clear();
        notifyListeners();
      }
    }
  }

  void updateSettings(void Function(FlozSettings s) mutate) {
    final prevCfg = cachedXrayJson;
    final prevAuto = settings.autoPickFastest;
    final prevTun = settings.tunMode;
    final prevApps = settings.disallowedApps.join(',');
    mutate(settings);
    ErrorReportService.instance.httpProxyPort = settings.httpPort;
    _rebuildCachedConfig();
    _schedulePersist();
    if ((isDesktopWindows && prevAuto != settings.autoPickFastest) ||
        prevCfg != cachedXrayJson ||
        prevTun != settings.tunMode ||
        prevApps != settings.disallowedApps.join(',')) {
      _scheduleRestartVpn();
    }
    notifyListeners();
  }

  void addBypassDomain(String domain) {
    var d = domain.trim().toLowerCase();
    if (d.isEmpty) return;
    // Normalize URLs / wildcards / www / trailing slashes into clean Xray domain tokens
    d = d.replaceFirst(RegExp(r'^https?://'), '');
    final slashIdx = d.indexOf('/');
    if (slashIdx != -1) d = d.substring(0, slashIdx);
    final qIdx = d.indexOf('?');
    if (qIdx != -1) d = d.substring(0, qIdx);
    final hIdx = d.indexOf('#');
    if (hIdx != -1) d = d.substring(0, hIdx);
    final colonIdx = d.indexOf(':');
    if (colonIdx != -1) d = d.substring(0, colonIdx);
    d = d.replaceFirst(RegExp(r'^\*\.'), '').replaceAll(RegExp(r'^\.+|\.+$'), '');
    if (d.startsWith('www.') && d.substring(4).contains('.')) {
      d = d.substring(4);
    }
    if (d.isEmpty || d.contains(' ') || !d.contains('.') || settings.bypassDomains.contains(d)) {
      return;
    }
    settings.bypassDomains.add(d);
    _rebuildCachedConfig();
    _schedulePersist();
    _scheduleRestartVpn();
    notifyListeners();
  }

  void removeBypassDomain(String domain) {
    settings.bypassDomains.remove(domain);
    _rebuildCachedConfig();
    _schedulePersist();
    _scheduleRestartVpn();
    notifyListeners();
  }

  Future<void> resetDemoData() async {
    cancelPingAll(notify: false);
    autoSelect.clear();
    _stopSession();
    _persistTimer?.cancel();
    selectedSubscriptionId = null;
    cachedXrayJson = null;
    _lastPingAt = null;
    routingMode = RoutingMode.rule;
    settings = FlozSettings();
    lastVpnError = null;
    checksArePreviewSample = false;
    exitIp = null;
    lastCheckAt = null;
    serviceResults = ServiceChecker.defaultTargets
        .map((t) => ServiceCheckResult(target: t))
        .toList();
    servers = [];
    subscriptions = [];
    activeServerId = null;
    customXrayJson = null;
    await _storage.clearAll();
    if (_seedDemo) {
      _loadDemoData();
      await _persist();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _desktopClosed = true;
    cancelPingAll(notify: false);
    _request++;
    _sessionTimer?.cancel();
    _connectTimer?.cancel();
    _restartTimer?.cancel();
    if (_persistTimer?.isActive ?? false) {
      _persistTimer?.cancel();
      _persist();
    }
    sessionDurationNotifier.dispose();
    liveSpeedNotifier.dispose();
    trafficHistoryNotifier.dispose();
    super.dispose();
  }
}
