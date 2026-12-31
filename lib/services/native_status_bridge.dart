import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NativeVpnSnapshot {
  const NativeVpnSnapshot({
    required this.running,
    required this.state,
    this.startedAtMs = 0,
    this.country = '',
    this.nodeName = '',
    this.nodeId = '',
    this.error,
  });

  final bool running;
  final String state;
  final int startedAtMs;
  final String country;
  final String nodeName;
  final String nodeId;
  final String? error;

  factory NativeVpnSnapshot.fromMap(Map<dynamic, dynamic>? raw) {
    if (raw == null) {
      return const NativeVpnSnapshot(running: false, state: 'disconnected');
    }
    return NativeVpnSnapshot(
      running: raw['running'] == true,
      state: raw['state']?.toString() ?? 'disconnected',
      startedAtMs: (raw['startedAtMs'] as num?)?.toInt() ?? 0,
      country: raw['country']?.toString() ?? '',
      nodeName: raw['nodeName']?.toString() ?? '',
      nodeId: raw['nodeId']?.toString() ?? '',
      error: raw['error']?.toString(),
    );
  }
}

class IslandStatus {
  const IslandStatus({
    required this.apiLevel,
    required this.supportsNative,
    required this.canPostPromoted,
    required this.hasOverlay,
    this.liveUpdateStatus = '',
  });

  final int apiLevel;
  final bool supportsNative;
  final bool canPostPromoted;
  final bool hasOverlay;
  final String liveUpdateStatus;

  /// True when the OS can display the status bar / Origin Island capsule with NO overlay permission.
  bool get worksWithoutOverlay => supportsNative && canPostPromoted;
}

class DisplayPerfInfo {
  const DisplayPerfInfo({
    required this.isPowerSaveMode,
    required this.refreshRate,
    required this.maxRefreshRate,
  });

  final bool isPowerSaveMode;
  final double refreshRate;
  final double maxRefreshRate;
}

class LocalProxyInfo {
  const LocalProxyInfo({
    required this.running,
    required this.httpPort,
    this.host = '127.0.0.1',
    this.user = '',
    this.pass = '',
  });

  final bool running;
  final String host;
  final int httpPort;
  final String user;
  final String pass;

  bool get hasAuth => user.isNotEmpty && pass.isNotEmpty;
}

class TrafficStatsSnapshot {
  const TrafficStatsSnapshot({
    this.rxBps = 0,
    this.txBps = 0,
    this.totalRx = 0,
    this.totalTx = 0,
  });

  final int rxBps;
  final int txBps;
  final int totalRx;
  final int totalTx;

  int get totalBytes => totalRx + totalTx;

  static String formatSpeed(int bps) {
    if (bps < 512) return '0 КБ/с';
    final kb = bps / 1024.0;
    if (kb < 1000) return '${kb.round()} КБ/с';
    final mb = kb / 1024.0;
    return mb < 10 ? '${mb.toStringAsFixed(1)} МБ/с' : '${mb.round()} МБ/с';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes Б';
    final kb = bytes / 1024.0;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} КБ';
    final mb = kb / 1024.0;
    if (mb < 1024) return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} МБ';
    final gb = mb / 1024.0;
    return '${gb.toStringAsFixed(2)} ГБ';
  }
}

/// VPN controls and deep links are shared with iOS. [isSupported] gates Android-only
/// services such as the APK installer, notification island and per-app routing.
class NativeStatusBridge {
  static const _channel = MethodChannel('org.flozvpn/native_status');
  static bool _handlerInstalled = false;
  static void Function(NativeVpnSnapshot snap)? _vpnStateListener;
  static void Function(String uri)? _deepLinkListener;
  static VoidCallback? _quickConnectListener;
  static bool _pendingQuickConnect = false;
  static final Map<int, void Function(String id, int pingMs)> _urlTestListeners = {};
  static final List<String> _bufferedDeepLinks = [];

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get supportsVpn => isSupported || isIOS;

  static void _ensureChannelHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onVpnStateChanged') {
        final args = call.arguments as Map<dynamic, dynamic>?;
        _vpnStateListener?.call(NativeVpnSnapshot.fromMap(args));
      } else if (call.method == 'onDisconnectTap') {
        _vpnStateListener?.call(
          const NativeVpnSnapshot(running: false, state: 'disconnected'),
        );
      } else if (call.method == 'onQuickConnect') {
        final listener = _quickConnectListener;
        if (listener != null) {
          listener();
        } else {
          _pendingQuickConnect = true;
        }
      } else if (call.method == 'onDeepLink') {
        final uri = call.arguments?.toString().trim() ?? '';
        if (uri.isEmpty) return;
        final listener = _deepLinkListener;
        if (listener != null) {
          listener(uri);
        } else {
          _bufferedDeepLinks.add(uri);
        }
      } else if (call.method == 'onUrlTestProgress') {
        final args = call.arguments as Map<dynamic, dynamic>?;
        if (args == null) return;
        final runId = (args['runId'] as num?)?.toInt();
        final id = args['id']?.toString();
        final pingMs = (args['pingMs'] as num?)?.toInt();
        if (runId != null && id != null && pingMs != null) {
          _urlTestListeners[runId]?.call(id, pingMs);
        }
      }
    });
  }

  static void listenVpnState(void Function(NativeVpnSnapshot snap) onState) {
    if (!supportsVpn) return;
    _vpnStateListener = onState;
    _ensureChannelHandler();
  }

  /// Registers a deep-link listener for `nori://` URIs and drains any pending launch URI.
  static Future<void> listenDeepLinks(void Function(String uri) onLink) async {
    if (!supportsVpn) return;
    _deepLinkListener = onLink;
    _ensureChannelHandler();
    if (_bufferedDeepLinks.isNotEmpty) {
      final pending = List<String>.from(_bufferedDeepLinks);
      _bufferedDeepLinks.clear();
      for (final uri in pending) {
        onLink(uri);
      }
    }
    final initial = await getInitialDeepLink();
    if (initial != null && initial.isNotEmpty) {
      onLink(initial);
    }
  }

  static void detachDeepLinks(void Function(String uri) onLink) {
    if (_deepLinkListener == onLink) {
      _deepLinkListener = null;
    }
  }

  static void listenQuickConnect(VoidCallback onQuickConnect) {
    if (!isSupported) return;
    _quickConnectListener = onQuickConnect;
    _ensureChannelHandler();
    if (_pendingQuickConnect) {
      _pendingQuickConnect = false;
      onQuickConnect();
    }
  }

  static void detachQuickConnect(VoidCallback onQuickConnect) {
    if (_quickConnectListener == onQuickConnect) {
      _quickConnectListener = null;
    }
  }

  static Future<String?> getInitialDeepLink() async {
    if (!supportsVpn) return null;
    try {
      final raw = await _channel.invokeMethod<String>('getInitialDeepLink');
      final trimmed = raw?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (_) {
      return null;
    }
  }

  static Future<String> startVpn({
    required String configJson,
    required String country,
    required String nodeName,
    String nodeId = '',
    required int socksPort,
    required String dnsServer,
    required int startedAtMs,
    required bool islandEnabled,
    bool tunMode = true,
    List<String> disallowedApps = const [],
  }) async {
    if (!supportsVpn) return 'unsupported';
    try {
      return await _channel.invokeMethod<String>('startVpn', {
            'configJson': configJson,
            if (isIOS) 'dnsServer': dnsServer,
            'country': country,
            'nodeName': nodeName,
            'nodeId': nodeId,
            'socksPort': socksPort,
            'mtu': 1500,
            'startedAtMs': startedAtMs,
            'islandEnabled': true,
            'tunMode': tunMode,
            'disallowedApps': disallowedApps.join(','),
          }) ??
          (isIOS ? 'error:Нет ответа от VPN на iPhone' : 'started');
    } catch (e) {
      if (isIOS) return 'error:Не удалось связаться с VPN на iPhone';
      return 'error:$e';
    }
  }

  static Future<void> stopVpn() async {
    if (!supportsVpn) return;
    try {
      await _channel.invokeMethod('stopVpn');
    } catch (_) {}
  }

  static Future<bool> isVpnRunning() async {
    if (!supportsVpn) return false;
    try {
      return await _channel.invokeMethod<bool>('isVpnRunning') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Returns ephemeral localhost HTTP proxy port & per-session credentials on Android.
  static Future<LocalProxyInfo?> getLocalProxyInfo() async {
    if (!isSupported) return null;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getLocalProxyInfo');
      if (raw == null) return null;
      final rawHost = raw['host']?.toString().trim() ?? '';
      return LocalProxyInfo(
        running: raw['running'] == true,
        host: rawHost.isNotEmpty ? rawHost : '127.0.0.1',
        httpPort: (raw['httpPort'] as num?)?.toInt() ?? 0,
        user: raw['user']?.toString() ?? '',
        pass: raw['pass']?.toString() ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<TrafficStatsSnapshot?> getTrafficStats() async {
    if (!isSupported) return null;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getTrafficStats');
      if (raw == null || raw['running'] != true) return null;
      return TrafficStatsSnapshot(
        rxBps: (raw['rxBps'] as num?)?.toInt() ?? 0,
        txBps: (raw['txBps'] as num?)?.toInt() ?? 0,
        totalRx: (raw['totalRx'] as num?)?.toInt() ?? 0,
        totalTx: (raw['totalTx'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> getCoreLogs() async {
    if (!isSupported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getCoreLogs');
      if (raw == null) return const [];
      return raw.map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<NativeVpnSnapshot?> getVpnState() async {
    if (!supportsVpn) return null;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getVpnState');
      return NativeVpnSnapshot.fromMap(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<DisplayPerfInfo?> getDisplayPerfInfo() async {
    if (!isSupported) return null;
    try {
      final raw =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('getDisplayPerfInfo');
      if (raw == null) return null;
      return DisplayPerfInfo(
        isPowerSaveMode: raw['isPowerSaveMode'] == true,
        refreshRate: (raw['refreshRate'] as num?)?.toDouble() ?? 60.0,
        maxRefreshRate: (raw['maxRefreshRate'] as num?)?.toDouble() ?? 60.0,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> setIslandEnabled(bool enabled) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('setIslandEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<bool> hasOverlayPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasOverlayPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<IslandStatus?> getIslandStatus() async {
    if (!isSupported) return null;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getIslandStatus');
      if (raw == null) return null;
      return IslandStatus(
        apiLevel: (raw['apiLevel'] as num?)?.toInt() ?? 0,
        supportsNative: raw['supportsNative'] == true,
        canPostPromoted: raw['canPostPromoted'] == true,
        hasOverlay: raw['hasOverlay'] == true,
        liveUpdateStatus: raw['liveUpdateStatus']?.toString() ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> openPromotedSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('openPromotedSettings');
    } catch (_) {}
  }

  static Future<void> openNotificationSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }

  static Future<void> requestOverlayPermission() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (_) {}
  }

  static Future<void> openAppInfoSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('openAppInfoSettings');
    } catch (_) {}
  }

  static Future<void> openVpnSettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('openVpnSettings');
    } catch (_) {}
  }

  static Future<void> openBatterySettings() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('openBatterySettings');
    } catch (_) {}
  }

  /// Returns device OS, OS version, model, and stable device ID for subscription headers (Android & iOS).
  static Future<Map<String, String>> getSubscriptionDeviceInfo() async {
    if (!supportsVpn) return const {};
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getSubscriptionDeviceInfo');
      if (raw == null) return const {};
      return raw.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
    } catch (_) {
      return const {};
    }
  }

  /// Lists launchable apps on Android (no QUERY_ALL_PACKAGES required).
  static Future<List<Map<String, String>>> getInstalledApps() async {
    if (!isSupported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => {
                'name': (m['name'] ?? '').toString(),
                'packageName': (m['packageName'] ?? '').toString(),
              })
          .where((m) => m['packageName']!.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> setPushEnabled(bool enabled) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('setPushEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<void> markAnnouncementSeen(String id) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('markAnnouncementSeen', {'id': id});
    } catch (_) {}
  }

  static Future<void> checkAnnouncementsNow() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('checkAnnouncementsNow');
    } catch (_) {}
  }

  static Future<void> requestNotificationPermission() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('requestNotificationPermission');
    } catch (_) {}
  }

  /// Cancels any active batch URL-test and terminates its temporary libxray.so process.
  static Future<void> cancelUrlTest() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod('cancelUrlTest');
    } catch (_) {}
  }

  /// Real end-to-end unified-delay URL-test via temporary embedded libxray.so.
  /// Streams individual node scores through [onProgress] as soon as each responds.
  /// Returns null on unsupported platforms or if the test core failed to start.
  static Future<Map<String, int>?> urlTestNodes(
    List<Map<String, String>> nodes, {
    int timeoutMs = 5000,
    String fragmentMode = 'off',
    int? runId,
    void Function(String id, int pingMs)? onProgress,
  }) async {
    if (!isSupported || nodes.isEmpty) return null;
    final effectiveRunId = runId ?? DateTime.now().microsecondsSinceEpoch.remainder(1 << 30);
    if (onProgress != null) {
      _ensureChannelHandler();
      _urlTestListeners[effectiveRunId] = onProgress;
    }
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'urlTestNodes',
        {
          'nodes': nodes,
          'timeoutMs': timeoutMs,
          'fragmentMode': fragmentMode,
          'runId': effectiveRunId,
        },
      );
      if (raw == null) return null;
      final out = <String, int>{};
      raw.forEach((k, v) {
        if (v is num) out[k.toString()] = v.toInt();
      });
      return out;
    } catch (_) {
      return null;
    } finally {
      _urlTestListeners.remove(effectiveRunId);
    }
  }

  static Future<String?> getUpdatesCacheDir() async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<String>('getUpdatesCacheDir');
    } catch (_) {
      return null;
    }
  }

  static Future<String> installApk({
    required String path,
    String expectedSha256 = '',
  }) async {
    if (!isSupported) return 'unsupported';
    try {
      return await _channel.invokeMethod<String>('installApk', {
            'path': path,
            'expectedSha256': expectedSha256,
          }) ??
          'error:empty';
    } catch (e) {
      return 'error:$e';
    }
  }

  /// Safe hardware/OS metadata for crash diagnostics (no IMEI, serials, or keys).
  static Future<Map<String, String>> getDeviceInfo() async {
    if (!supportsVpn) return const {};
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getDeviceInfo');
      if (raw == null) return const {};
      return raw.map((k, v) => MapEntry(k.toString(), (v ?? '').toString()));
    } catch (_) {
      return const {};
    }
  }
}
