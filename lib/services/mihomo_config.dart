import 'dart:convert';

import '../models/floz_models.dart';

/// Builds a complete Mihomo (Clash Meta) YAML configuration from Nori [ServerNode]s,
/// [RoutingMode], and [FlozSettings].
class MihomoConfigBuilder {
  static String _yamlStr(String value) => jsonEncode(value);

  /// Stable Mihomo proxy identifier derived from [ServerNode.id] so switching
  /// nodes via REST API never collides on duplicate server display names.
  static String proxyNameFor(ServerNode node) => 'node_${node.id}';

  static Map<String, dynamic> buildProxyMap(ServerNode node, FlozSettings settings) {
    final name = proxyNameFor(node);
    final base = <String, dynamic>{
      'name': name,
      'server': node.host,
      'port': node.port,
      'udp': true,
    };

    switch (node.protocol) {
      case ProxyProtocol.vless:
        base['type'] = 'vless';
        base['uuid'] = node.uuidOrPass;
        final isReality = node.security.toLowerCase() == 'reality' || node.publicKey.isNotEmpty;
        final isTls = isReality || node.security.toLowerCase() == 'tls';
        base['tls'] = isTls;
        if (node.flow.isNotEmpty && (node.network.isEmpty || node.network == 'tcp')) {
          base['flow'] = node.flow;
        }
        if (node.sni.isNotEmpty) {
          base['servername'] = node.sni;
        }
        if (node.fingerprint.isNotEmpty) {
          base['client-fingerprint'] = node.fingerprint;
        }
        if (isReality && node.publicKey.isNotEmpty) {
          base['reality-opts'] = <String, dynamic>{
            'public-key': node.publicKey,
            if (node.shortId.isNotEmpty) 'short-id': node.shortId,
          };
        }
        _attachTransport(base, node);
        break;

      case ProxyProtocol.vmess:
        base['type'] = 'vmess';
        base['uuid'] = node.uuidOrPass;
        base['alterId'] = 0;
        base['cipher'] = node.cipher.isNotEmpty ? node.cipher : 'auto';
        base['tls'] = node.security.toLowerCase() == 'tls';
        if (node.sni.isNotEmpty) {
          base['servername'] = node.sni;
        }
        if (node.fingerprint.isNotEmpty) {
          base['client-fingerprint'] = node.fingerprint;
        }
        _attachTransport(base, node);
        break;

      case ProxyProtocol.trojan:
        base['type'] = 'trojan';
        base['password'] = node.uuidOrPass;
        if (node.sni.isNotEmpty) {
          base['sni'] = node.sni;
        }
        if (node.fingerprint.isNotEmpty) {
          base['client-fingerprint'] = node.fingerprint;
        }
        _attachTransport(base, node);
        break;

      case ProxyProtocol.shadowsocks:
        base['type'] = 'ss';
        base['cipher'] = node.cipher.isNotEmpty ? node.cipher : 'aes-256-gcm';
        base['password'] = node.uuidOrPass;
        break;

      case ProxyProtocol.hysteria2:
        base['type'] = 'hysteria2';
        base['password'] = node.uuidOrPass;
        if (node.sni.isNotEmpty) {
          base['sni'] = node.sni;
        }
        if (node.alpn.isNotEmpty) {
          base['alpn'] = node.alpn
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
        if (settings.hy2UpMbps > 0) {
          base['up'] = '${settings.hy2UpMbps} Mbps';
        }
        if (settings.hy2DownMbps > 0) {
          base['down'] = '${settings.hy2DownMbps} Mbps';
        }
        final uri = Uri.tryParse(node.rawUri);
        final obfs = uri?.queryParameters['obfs'] ?? '';
        final obfsPass = uri?.queryParameters['obfs-password'] ?? '';
        if (obfs.isNotEmpty) {
          base['obfs'] = obfs;
          if (obfsPass.isNotEmpty) base['obfs-password'] = obfsPass;
        }
        if ((uri?.queryParameters['insecure'] ?? '') == '1') {
          base['skip-cert-verify'] = true;
        }
        break;
    }

    return base;
  }

  static void _attachTransport(Map<String, dynamic> target, ServerNode node) {
    final net = node.network.toLowerCase();
    if (net == 'ws' || net == 'websocket') {
      target['network'] = 'ws';
      target['ws-opts'] = <String, dynamic>{
        'path': node.path.isNotEmpty ? node.path : '/',
        if (node.hostHeader.isNotEmpty)
          'headers': <String, dynamic>{'Host': node.hostHeader},
      };
    } else if (net == 'grpc') {
      target['network'] = 'grpc';
      target['grpc-opts'] = <String, dynamic>{
        'grpc-service-name': node.serviceName.isNotEmpty ? node.serviceName : 'grpc',
      };
    } else if (net == 'h2' || net == 'http') {
      target['network'] = 'h2';
      target['h2-opts'] = <String, dynamic>{
        'path': node.path.isNotEmpty ? node.path : '/',
        if (node.hostHeader.isNotEmpty) 'host': [node.hostHeader],
      };
    } else if (net == 'httpupgrade') {
      target['network'] = 'ws';
      target['ws-opts'] = <String, dynamic>{
        'path': node.path.isNotEmpty ? node.path : '/',
        'v2ray-http-upgrade': true,
        if (node.hostHeader.isNotEmpty)
          'headers': <String, dynamic>{'Host': node.hostHeader},
      };
    } else {
      target['network'] = 'tcp';
    }

    if (node.alpn.isNotEmpty) {
      final list = node.alpn
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.isNotEmpty) target['alpn'] = list;
    }
  }

  static String mihomoMode(RoutingMode mode) {
    switch (mode) {
      case RoutingMode.rule:
        return 'rule';
      case RoutingMode.global:
        return 'global';
      case RoutingMode.direct:
        return 'direct';
    }
  }

  static String buildYaml({
    required List<ServerNode> nodes,
    required ServerNode active,
    required RoutingMode mode,
    required FlozSettings settings,
    required int mixedPort,
    required int apiPort,
    required String apiSecret,
    required bool enableTun,
    bool hasGeosite = true,
    bool hasGeoip = true,
  }) {
    final uniqueNodes = <ServerNode>[];
    final seen = <String>{};
    for (final n in [active, ...nodes]) {
      if (n.isDemo || n.host.trim().isEmpty) continue;
      if (seen.add(n.id)) uniqueNodes.add(n);
    }

    final proxyNames = uniqueNodes.map(proxyNameFor).toList();
    final activeProxy = proxyNameFor(active);
    final dnsIp = settings.dnsServer.trim().isNotEmpty ? settings.dnsServer.trim() : '1.1.1.1';

    final buf = StringBuffer();
    buf.writeln('mixed-port: $mixedPort');
    buf.writeln('allow-lan: false');
    buf.writeln('bind-address: 127.0.0.1');
    // The global selector is independent of PROXY. Route global traffic
    // through the selected node instead of relying on its default selection.
    buf.writeln('mode: ${mode == RoutingMode.global ? 'rule' : mihomoMode(mode)}');
    buf.writeln('log-level: warning');
    buf.writeln('ipv6: false');
    buf.writeln('unified-delay: true');
    buf.writeln('tcp-concurrent: true');
    buf.writeln('find-process-mode: strict');
    buf.writeln('keep-alive-interval: 30');
    buf.writeln('keep-alive-idle: 30');
    buf.writeln('geodata-mode: true');
    buf.writeln('external-controller: 127.0.0.1:$apiPort');
    buf.writeln('secret: ${_yamlStr(apiSecret)}');
    buf.writeln('profile:');
    buf.writeln('  store-selected: false');
    buf.writeln('  store-fake-ip: true');
    buf.writeln('');

    buf.writeln('dns:');
    buf.writeln('  enable: true');
    buf.writeln('  ipv6: false');
    buf.writeln('  enhanced-mode: fake-ip');
    buf.writeln('  fake-ip-range: 198.18.0.1/16');
    buf.writeln('  respect-rules: true');
    buf.writeln('  default-nameserver:');
    buf.writeln('    - $dnsIp');
    buf.writeln('    - 8.8.8.8');
    buf.writeln('  proxy-server-nameserver:');
    buf.writeln('    - $dnsIp');
    buf.writeln('    - 8.8.8.8');
    buf.writeln('  nameserver:');
    if (settings.dohEnabled) {
      buf.writeln('    - https://1.1.1.1/dns-query');
      buf.writeln('    - https://8.8.8.8/dns-query');
    } else {
      buf.writeln('    - $dnsIp');
      buf.writeln('    - 8.8.8.8');
    }
    buf.writeln('  direct-nameserver:');
    buf.writeln('    - 77.88.8.8');
    buf.writeln('    - 1.1.1.1');
    buf.writeln('  fake-ip-filter:');
    buf.writeln('    - "*.lan"');
    buf.writeln('    - "*.local"');
    buf.writeln('    - "localhost.ptlogin2.qq.com"');
    buf.writeln('    - "+.msftconnecttest.com"');
    buf.writeln('    - "+.msftncsi.com"');
    buf.writeln('');

    buf.writeln('tun:');
    buf.writeln('  enable: ${enableTun ? 'true' : 'false'}');
    buf.writeln('  stack: mixed');
    buf.writeln('  auto-route: true');
    buf.writeln('  auto-detect-interface: true');
    buf.writeln('  strict-route: true');
    buf.writeln('  dns-hijack:');
    buf.writeln('    - any:53');
    buf.writeln('    - tcp://any:53');
    buf.writeln('');

    buf.writeln('proxies:');
    for (final node in uniqueNodes) {
      // Valid JSON object is valid flow-style YAML in Mihomo (zero indentation bugs!)
      buf.writeln('  - ${jsonEncode(buildProxyMap(node, settings))}');
    }
    buf.writeln('');

    buf.writeln('proxy-groups:');
    final selectList = <String>[
      if (settings.autoPickFastest && proxyNames.length > 1) 'AUTO',
      activeProxy,
      for (final n in proxyNames)
        if (n != activeProxy) n,
      if (!settings.autoPickFastest && proxyNames.length > 1) 'AUTO',
      if (proxyNames.length > 1) 'FALLBACK',
    ];
    buf.writeln('  - name: PROXY');
    buf.writeln('    type: select');
    buf.writeln('    proxies:');
    for (final p in selectList) {
      buf.writeln('      - ${_yamlStr(p)}');
    }
    if (proxyNames.length > 1) {
      buf.writeln('  - name: AUTO');
      buf.writeln('    type: url-test');
      buf.writeln('    url: https://www.gstatic.com/generate_204');
      buf.writeln('    interval: 180');
      buf.writeln('    tolerance: 45');
      buf.writeln('    proxies:');
      for (final p in proxyNames) {
        buf.writeln('      - ${_yamlStr(p)}');
      }
      buf.writeln('  - name: FALLBACK');
      buf.writeln('    type: fallback');
      buf.writeln('    url: https://www.gstatic.com/generate_204');
      buf.writeln('    interval: 180');
      buf.writeln('    proxies:');
      for (final p in proxyNames) {
        buf.writeln('      - ${_yamlStr(p)}');
      }
    }
    buf.writeln('');

    buf.writeln('rules:');
    if (mode == RoutingMode.global) {
      buf.writeln('  - MATCH,PROXY');
      return buf.toString();
    }
    if (settings.blockAds && hasGeosite) {
      buf.writeln('  - GEOSITE,category-ads-all,REJECT');
    }
    if (settings.blockQuic) {
      buf.writeln('  - AND,((NETWORK,UDP),(DST-PORT,443)),REJECT');
    }
    for (final raw in settings.bypassDomains) {
      final d = raw.trim().toLowerCase();
      if (d.isEmpty || d.contains(',') || d.contains(' ')) continue;
      buf.writeln('  - DOMAIN-SUFFIX,$d,DIRECT');
    }
    if (settings.bypassLan) {
      buf.writeln('  - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve');
      buf.writeln('  - IP-CIDR,10.0.0.0/8,DIRECT,no-resolve');
      buf.writeln('  - IP-CIDR,172.16.0.0/12,DIRECT,no-resolve');
      buf.writeln('  - IP-CIDR,192.168.0.0/16,DIRECT,no-resolve');
      if (hasGeoip) {
        buf.writeln('  - GEOIP,private,DIRECT,no-resolve');
      }
    }
    if (settings.bypassRu) {
      buf.writeln('  - DOMAIN-SUFFIX,ru,DIRECT');
      buf.writeln('  - DOMAIN-SUFFIX,xn--p1ai,DIRECT');
      if (hasGeosite) {
        buf.writeln('  - GEOSITE,category-ru,DIRECT');
      }
      if (hasGeoip) {
        buf.writeln('  - GEOIP,RU,DIRECT,no-resolve');
      }
    }
    buf.writeln('  - MATCH,PROXY');

    return buf.toString();
  }
}
