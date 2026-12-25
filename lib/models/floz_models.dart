enum ProxyProtocol {
  vless('VLESS'),
  vmess('VMESS'),
  trojan('TROJAN'),
  shadowsocks('SS'),
  hysteria2('HY2');

  const ProxyProtocol(this.label);
  final String label;

  static ProxyProtocol fromString(String value) {
    final v = value.toLowerCase();
    if (v == 'ss' || v == 'shadowsocks') return ProxyProtocol.shadowsocks;
    if (v == 'hy2' || v == 'hysteria2' || v == 'hysteria') return ProxyProtocol.hysteria2;
    return ProxyProtocol.values.firstWhere(
      (e) => e.name == v || e.label.toLowerCase() == v,
      orElse: () => ProxyProtocol.vless,
    );
  }
}

enum RoutingMode {
  rule('Правила', 'РФ и локальная сеть — напрямую'),
  global('Глобально', 'Весь трафик через Nori'),
  direct('Прямой', 'Напрямую без прокси');

  const RoutingMode(this.label, this.hint);
  final String label;
  final String hint;

  static RoutingMode fromString(String value) {
    return RoutingMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => RoutingMode.rule,
    );
  }
}

enum TunnelStatus { disconnected, connecting, connected }

enum ProbeState { idle, checking, ok, slow, blocked }

class ServiceTarget {
  const ServiceTarget({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.url,
    required this.badgeHex,
    this.expectDirect = false,
  });

  final String id;
  final String name;
  final String subtitle;
  final String url;
  final int badgeHex;
  final bool expectDirect;
}

class ServiceCheckResult {
  ServiceCheckResult({
    required this.target,
    this.state = ProbeState.idle,
    this.latencyMs,
    this.statusCode,
    this.detail = 'Не проверено',
    this.viaProxy = false,
    this.isDemo = false,
  });

  final ServiceTarget target;
  ProbeState state;
  int? latencyMs;
  int? statusCode;
  String detail;
  bool viaProxy;
  bool isDemo;
}

class ServerNode {
  ServerNode({
    required this.id,
    required this.name,
    required this.protocol,
    required this.host,
    required this.port,
    required this.rawUri,
    this.group = 'Nori',
    this.country = 'EU',
    this.network = 'tcp',
    this.security = 'reality',
    this.sni = '',
    this.uuidOrPass = '',
    this.flow = '',
    this.publicKey = '',
    this.shortId = '',
    this.fingerprint = 'chrome',
    this.spiderX = '',
    this.path = '',
    this.hostHeader = '',
    this.serviceName = '',
    this.alpn = '',
    this.cipher = '',
    this.pingMs,
    this.favorite = false,
    this.isDemo = false,
    this.locked = false,
  });

  final String id;
  final String name;
  final ProxyProtocol protocol;
  final String host;
  final int port;
  final String rawUri;
  final String group;
  final String country;
  final String network;
  final String security;
  final String sni;
  final String uuidOrPass;
  final String flow;
  final String publicKey;
  final String shortId;
  final String fingerprint;
  final String spiderX;
  final String path;
  final String hostHeader;
  final String serviceName;
  final String alpn;
  final String cipher;
  final bool isDemo;
  bool locked;
  bool favorite;
  int? pingMs; // null = not measured, -1 = timeout

  static final _emojiFlagPrefix = RegExp(
    r'^(?:[\u{1F1E6}-\u{1F1FF}]{2}|\s|[-–—·•|])+',
    unicode: true,
  );

  /// Clean server title without duplicate leading emoji flags (the UI draws a crisp vector flag).
  String get displayName {
    final cleaned = name.replaceFirst(_emojiFlagPrefix, '').trim();
    return cleaned.isEmpty ? name : cleaned;
  }

  String get maskedHost {
    if (host.length <= 10) return host;
    return '${host.substring(0, 4)}•••${host.substring(host.length - 4)}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'protocol': protocol.name,
        'host': host,
        'port': port,
        'rawUri': rawUri,
        'group': group,
        'country': country,
        'network': network,
        'security': security,
        'sni': sni,
        'uuidOrPass': uuidOrPass,
        'flow': flow,
        'publicKey': publicKey,
        'shortId': shortId,
        'fingerprint': fingerprint,
        'spiderX': spiderX,
        'path': path,
        'hostHeader': hostHeader,
        'serviceName': serviceName,
        'alpn': alpn,
        'cipher': cipher,
        'pingMs': pingMs,
        'favorite': favorite,
        'isDemo': isDemo,
        'locked': locked,
      };

  factory ServerNode.fromJson(Map<String, dynamic> json) => ServerNode(
        id: json['id'] as String? ?? '${DateTime.now().microsecondsSinceEpoch}',
        name: json['name'] as String? ?? 'Локация',
        protocol: ProxyProtocol.fromString(json['protocol'] as String? ?? 'vless'),
        host: json['host'] as String? ?? '',
        port: (json['port'] as num?)?.toInt() ?? 443,
        rawUri: json['rawUri'] as String? ?? '',
        group: json['group'] as String? ?? 'Nori',
        country: json['country'] as String? ?? 'EU',
        network: json['network'] as String? ?? 'tcp',
        security: json['security'] as String? ?? 'reality',
        sni: json['sni'] as String? ?? '',
        uuidOrPass: json['uuidOrPass'] as String? ?? '',
        flow: json['flow'] as String? ?? '',
        publicKey: json['publicKey'] as String? ?? '',
        shortId: json['shortId'] as String? ?? '',
        fingerprint: json['fingerprint'] as String? ?? 'chrome',
        spiderX: json['spiderX'] as String? ?? '',
        path: json['path'] as String? ?? '',
        hostHeader: json['hostHeader'] as String? ?? '',
        serviceName: json['serviceName'] as String? ?? '',
        alpn: json['alpn'] as String? ?? '',
        cipher: json['cipher'] as String? ?? '',
        favorite: json['favorite'] == true,
        pingMs: (json['pingMs'] as num?)?.toInt(),
        locked: json['locked'] == true,
        isDemo: json['isDemo'] as bool? ?? false,
      );
}

class SubscriptionInfo {
  SubscriptionInfo({
    required this.id,
    required this.name,
    required this.url,
    required this.updatedAt,
    required this.count,
    this.usedBytes = 0,
    this.totalBytes = 0,
    this.expireAt,
    this.announce = '',
    this.updateIntervalHours = 12,
    this.isDemo = false,
    this.locked = false,
  });

  final String id;
  final String name;
  final String url;
  DateTime updatedAt;
  int count;
  int usedBytes;
  int totalBytes;
  DateTime? expireAt;
  String announce;
  int updateIntervalHours;
  final bool locked;
  bool isDemo;

  double get usageRatio {
    if (totalBytes <= 0) return 0;
    return (usedBytes / totalBytes).clamp(0.0, 1.0);
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 ГБ';
    const gb = 1024 * 1024 * 1024;
    const tb = 1024.0 * gb;
    if (bytes >= tb) return '${(bytes / tb).toStringAsFixed(2)} ТБ';
    return '${(bytes / gb).toStringAsFixed(1)} ГБ';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'updatedAt': updatedAt.toIso8601String(),
        'count': count,
        'usedBytes': usedBytes,
        'totalBytes': totalBytes,
        'expireAt': expireAt?.toIso8601String(),
        'announce': announce,
        'updateIntervalHours': updateIntervalHours,
        'isDemo': isDemo,
        'locked': locked,
      };

  factory SubscriptionInfo.fromJson(Map<String, dynamic> json) =>
      SubscriptionInfo(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? 'Nori',
        url: json['url'] as String? ?? '',
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
            DateTime.now(),
        count: (json['count'] as num?)?.toInt() ?? 0,
        usedBytes: (json['usedBytes'] as num?)?.toInt() ?? 0,
        totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
        expireAt: DateTime.tryParse(json['expireAt'] as String? ?? ''),
        announce: json['announce'] as String? ?? '',
        updateIntervalHours: ((json['updateIntervalHours'] as num?)?.toInt() ?? 12).clamp(1, 168),
        locked: json['locked'] == true,
        isDemo: json['isDemo'] as bool? ?? false,
      );
}

class FlozSettings {
  FlozSettings({
    this.bypassRu = true,
    this.bypassLan = true,
    this.blockAds = true,
    this.dohEnabled = true,
    this.tunMode = true,
    this.systemProxyEnabled = true,
    this.desktopTunEnabled = false,
    this.minimizeToTray = true,
    this.launchAtLogin = false,
    this.tcpFastOpen = true,
    this.blockQuic = true,
    this.fragmentMode = 'off',
    this.hy2UpMbps = 0,
    this.hy2DownMbps = 0,
    this.autoPickFastest = false,
    this.autoCheckOnConnect = true,
    this.muxEnabled = false,
    this.dnsServer = '1.1.1.1',
    this.autoUpdateSubs = true,
    this.haptics = true,
    this.sendHwid = true,
    this.cameraIslandEnabled = true,
    this.islandPromptShown = false,
    this.socksPort = 10808,
    this.httpPort = 10809,
    this.apiPort = 10085,
    List<String>? bypassDomains,
    List<String>? disallowedApps,
  })  : bypassDomains = bypassDomains ??
            ['gosuslugi.ru', 'sberbank.ru', 'tbank.ru', 'yandex.ru', 'ozon.ru'],
        disallowedApps = disallowedApps ?? [];

  bool bypassRu;
  bool bypassLan;
  bool blockAds;
  bool dohEnabled;
  bool tunMode;
  bool systemProxyEnabled;
  bool desktopTunEnabled;
  bool minimizeToTray;
  bool launchAtLogin;
  bool tcpFastOpen;
  bool blockQuic;
  String fragmentMode; // 'off' | 'soft' | 'strong'
  int hy2UpMbps;
  int hy2DownMbps;
  bool autoPickFastest;
  bool autoCheckOnConnect;
  bool muxEnabled;
  String dnsServer;
  bool autoUpdateSubs;
  bool haptics;
  bool sendHwid;
  bool cameraIslandEnabled;
  bool islandPromptShown;
  int socksPort;
  int httpPort;
  int apiPort;
  List<String> bypassDomains;
  List<String> disallowedApps;

  Map<String, dynamic> toJson() => {
        'bypassRu': bypassRu,
        'bypassLan': bypassLan,
        'blockAds': blockAds,
        'dohEnabled': dohEnabled,
        'tunMode': tunMode,
        'systemProxyEnabled': systemProxyEnabled,
        'desktopTunEnabled': desktopTunEnabled,
        'minimizeToTray': minimizeToTray,
        'launchAtLogin': launchAtLogin,
        'tcpFastOpen': tcpFastOpen,
        'blockQuic': blockQuic,
        'fragmentMode': fragmentMode,
        'hy2UpMbps': hy2UpMbps,
        'hy2DownMbps': hy2DownMbps,
        'autoPickFastest': autoPickFastest,
        'autoCheckOnConnect': autoCheckOnConnect,
        'muxEnabled': muxEnabled,
        'dnsServer': dnsServer,
        'autoUpdateSubs': autoUpdateSubs,
        'haptics': haptics,
        'sendHwid': sendHwid,
        'cameraIslandEnabled': cameraIslandEnabled,
        'islandPromptShown': islandPromptShown,
        'socksPort': socksPort,
        'httpPort': httpPort,
        'apiPort': apiPort,
        'bypassDomains': bypassDomains,
        'disallowedApps': disallowedApps,
      };

  factory FlozSettings.fromJson(Map<String, dynamic> json) => FlozSettings(
        bypassRu: json['bypassRu'] as bool? ?? true,
        bypassLan: json['bypassLan'] as bool? ?? true,
        blockAds: json['blockAds'] as bool? ?? true,
        dohEnabled: json['dohEnabled'] as bool? ?? true,
        tunMode: json['tunMode'] as bool? ?? true,
        systemProxyEnabled: json['systemProxyEnabled'] as bool? ?? true,
        desktopTunEnabled: json['desktopTunEnabled'] as bool? ?? false,
        minimizeToTray: json['minimizeToTray'] as bool? ?? true,
        launchAtLogin: json['launchAtLogin'] as bool? ?? false,
        tcpFastOpen: json['tcpFastOpen'] as bool? ?? true,
        blockQuic: json['blockQuic'] as bool? ?? true,
        fragmentMode: (json['fragmentMode'] as String?) ?? 'off',
        hy2UpMbps: (json['hy2UpMbps'] as num?)?.toInt() ?? 0,
        hy2DownMbps: (json['hy2DownMbps'] as num?)?.toInt() ?? 0,
        autoPickFastest: json['autoPickFastest'] as bool? ?? false,
        autoCheckOnConnect: json['autoCheckOnConnect'] as bool? ?? true,
        muxEnabled: json['muxEnabled'] as bool? ?? false,
        dnsServer: json['dnsServer'] as String? ?? '1.1.1.1',
        autoUpdateSubs: json['autoUpdateSubs'] as bool? ?? true,
        haptics: json['haptics'] as bool? ?? true,
        sendHwid: json['sendHwid'] as bool? ?? true,
        cameraIslandEnabled: json['cameraIslandEnabled'] as bool? ?? true,
        islandPromptShown: json['islandPromptShown'] as bool? ?? false,
        socksPort: (json['socksPort'] as num?)?.toInt() ?? 10808,
        httpPort: (json['httpPort'] as num?)?.toInt() ?? 10809,
        apiPort: (json['apiPort'] as num?)?.toInt() ?? 10085,
        bypassDomains: (json['bypassDomains'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList(),
        disallowedApps: (json['disallowedApps'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList(),
      );
}
