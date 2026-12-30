import 'dart:convert';

import '../models/floz_models.dart';
import 'country_detector.dart';

/// Builds fast-connect Xray-core JSON configs and parses Xray JSON outbounds.
class XrayConfigBuilder {
  /// MXray injects its own in_proxy TUN. Only adapt Nori-generated routing.
  static String forPacketTunnel(String raw, {required bool custom}) {
    final config = jsonDecode(raw) as Map<String, dynamic>;
    final outbounds = config['outbounds'];
    if (outbounds is! List || outbounds.isEmpty) {
      throw const FormatException('Нет исходящего подключения Xray');
    }
    config.remove('inbounds');
    if (!custom) {
      config.remove('api');
      final rules = config['routing']['rules'] as List;
      rules.removeWhere((rule) => rule['outboundTag'] == 'api');
      // Send device DNS queries to the configured Xray resolver. Only match
      // packets arriving from the TUN, never the resolver's own traffic.
      outbounds.add({'tag': 'device-dns', 'protocol': 'dns'});
      rules.insert(0, {
        'type': 'field',
        'inboundTag': ['in_proxy'],
        'network': 'tcp,udp',
        'port': '53',
        'outboundTag': 'device-dns',
      });
    }
    return jsonEncode(config);
  }

  static bool _isDomainHost(String host) =>
      host.isNotEmpty &&
      !RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$').hasMatch(host) &&
      !host.contains(':');

  /// Applies optional user uTLS override (`randomized` / `chrome` / `firefox` / `safari` / `edge`)
  /// and replaces TSPU-flagged fingerprints (`qq`, `360`) with Xray-core's `randomized` rotation.
  static String _safeFingerprint(
    String raw, {
    String fallback = 'chrome',
    String override = 'auto',
  }) {
    final ov = override.trim().toLowerCase();
    if (ov.isNotEmpty && ov != 'auto') return ov;
    final fp = raw.trim().toLowerCase();
    if (fp.isEmpty) return fallback;
    if (fp == 'qq' || fp == '360') return 'randomized';
    return raw.trim();
  }

  static String buildJson({
    required ServerNode? active,
    required List<ServerNode> servers,
    required RoutingMode mode,
    required FlozSettings settings,
    List<ServerNode> failoverNodes = const [],
    bool pretty = true,
  }) {
    // Deduplicate optional failover pool while guaranteeing `active` is always first (proxy_0).
    final poolNodes = <ServerNode>[];
    if (active != null && failoverNodes.length >= 2 && mode != RoutingMode.direct) {
      final seen = <String>{active.id};
      poolNodes.add(active);
      for (final n in failoverNodes) {
        if (seen.add(n.id)) poolNodes.add(n);
        if (poolNodes.length >= 3) break;
      }
    }
    final useBalancer = poolNodes.length >= 2;

    final proxyOutbounds = <Map<String, dynamic>>[];
    if (useBalancer) {
      for (var i = 0; i < poolNodes.length; i++) {
        final ob = _buildOutbound(poolNodes[i], settings);
        ob['tag'] = 'proxy_$i';
        proxyOutbounds.add(ob);
      }
    } else {
      proxyOutbounds.add(
        active == null
            ? {
                'tag': 'proxy',
                'protocol': 'freedom',
                'settings': {},
              }
            : _buildOutbound(active, settings),
      );
    }

    final rules = <Map<String, dynamic>>[];
    final hasAnyHysteria = useBalancer
        ? poolNodes.any((n) => n.protocol == ProxyProtocol.hysteria2)
        : active?.protocol == ProxyProtocol.hysteria2;

    if (mode == RoutingMode.direct) {
      rules.add({
        'type': 'field',
        'network': 'tcp,udp',
        'outboundTag': 'direct',
      });
    } else {
      // Keep API traffic local & avoid routing RU DNS through foreign proxy
      rules.add({
        'type': 'field',
        'inboundTag': ['api-in'],
        'outboundTag': 'api',
      });
      if (settings.bypassLan) {
        rules.add({
          'type': 'field',
          'ip': ['geoip:private'],
          'outboundTag': 'direct',
        });
      }
      if (mode == RoutingMode.rule) {
        final hasDirectDns = settings.bypassRu || settings.bypassDomains.isNotEmpty;
        if (hasDirectDns) {
          rules.add({
            'type': 'field',
            'ip': ['77.88.8.8', '77.88.8.1'],
            'outboundTag': 'direct',
          });
        }
        // User-added direct domains ALWAYS take priority over ad-block and geosite lists.
        if (settings.bypassDomains.isNotEmpty) {
          rules.add({
            'type': 'field',
            'domain': settings.bypassDomains
                .map((d) => 'domain:${d.trim().toLowerCase()}')
                .toList(),
            'outboundTag': 'direct',
          });
        }
        if (settings.blockAds) {
          rules.add({
            'type': 'field',
            'domain': ['geosite:category-ads-all'],
            'outboundTag': 'block',
          });
        }
        if (settings.bypassRu) {
          rules.add({
            'type': 'field',
            'domain': ['geosite:category-ru'],
            'outboundTag': 'direct',
          });
          rules.add({
            'type': 'field',
            'ip': ['geoip:ru'],
            'outboundTag': 'direct',
          });
        }
      }
      // Drop UDP/443 (QUIC) on TCP-based nodes so browsers/YouTube immediately use HTTP/2 over
      // Vision/TCP in 1 RTT instead of stalling on UDP-over-TCP. Leave open on native Hysteria2!
      if (settings.blockQuic && active != null && !hasAnyHysteria) {
        rules.add({
          'type': 'field',
          'network': 'udp',
          'port': '443',
          'outboundTag': 'block',
        });
      }
      rules.add(
        useBalancer
            ? {
                'type': 'field',
                'network': 'tcp,udp',
                'balancerTag': 'auto_pool',
              }
            : {
                'type': 'field',
                'network': 'tcp,udp',
                'outboundTag': 'proxy',
              },
      );
    }

    // Deadlock-free DNS:
    // - Every proxy server's own domain (including failover backups) always resolves via
    //   system DNS ("localhost") so DoH blocking can never stall tunnel startup or failover.
    // - RU direct domains resolve via Yandex DNS (77.88.8.8) when bypassRu is on.
    // - Remote proxy domains use DoH with fallback enabled (no skipFallback trap!).
    final proxyDomainEntries = <String>{};
    if (useBalancer) {
      for (final n in poolNodes) {
        if (_isDomainHost(n.host)) proxyDomainEntries.add('full:${n.host}');
      }
    } else if (active != null && _isDomainHost(active.host)) {
      proxyDomainEntries.add('full:${active.host}');
    }

    final directDnsDomains = <String>[
      if (mode == RoutingMode.rule && settings.bypassRu) 'geosite:category-ru',
      if (mode == RoutingMode.rule)
        ...settings.bypassDomains.map((d) => 'domain:${d.trim().toLowerCase()}'),
    ];
    final dnsServers = <dynamic>[
      if (proxyDomainEntries.isNotEmpty)
        {
          'address': 'localhost',
          'domains': proxyDomainEntries.toList(),
        },
      if (directDnsDomains.isNotEmpty)
        {
          'address': '77.88.8.8',
          'domains': directDnsDomains,
        },
      if (settings.dohEnabled)
        {
          'address': 'https://${settings.dnsServer}/dns-query',
        }
      else
        settings.dnsServer,
      'localhost',
    ];

    final fragmentOutbounds = _buildFragmentOutbounds(proxyOutbounds, settings);

    final routing = <String, dynamic>{
      // "AsIs" avoids blocking DNS lookups on mobile networks when routing foreign domains
      // (literal RU IPs still match geoip:ru, and RU/custom domains match geosite/domain rules).
      'domainStrategy': 'AsIs',
      if (useBalancer)
        'balancers': [
          {
            'tag': 'auto_pool',
            'selector': ['proxy_'],
            'fallbackTag': 'proxy_0',
            'strategy': {'type': 'leastLoad'},
          },
        ],
      'rules': rules,
    };

    final config = <String, dynamic>{
      'log': {
        'loglevel': 'error',
      },
      'stats': <String, dynamic>{},
      'api': {
        'tag': 'api',
        'services': ['HandlerService', 'StatsService'],
      },
      if (useBalancer)
        'burstObservatory': {
          'subjectSelector': ['proxy_'],
          'pingConfig': {
            'destination': 'http://www.gstatic.com/generate_204',
            'interval': '45s',
            'timeout': '5s',
            'sampling': 3,
          },
        },
      'policy': {
        'levels': {
          '0': {
            'handshake': 5,
            'connIdle': 180,
            'uplinkOnly': 2,
            'downlinkOnly': 2,
            'bufferSize': 128,
          },
        },
        'system': {
          'statsOutboundUplink': true,
          'statsOutboundDownlink': true,
        },
      },
      'dns': {
        'queryStrategy': 'UseIPv4',
        'disableCache': false,
        'servers': dnsServers,
      },
      'inbounds': [
        {
          'tag': 'socks-in',
          'listen': '127.0.0.1',
          'port': settings.socksPort,
          'protocol': 'socks',
          'settings': {
            'auth': 'noauth',
            'udp': true,
          },
          'sniffing': {
            'enabled': true,
            'destOverride': ['http', 'tls', 'quic'],
            'routeOnly': true,
          },
        },
        {
          'tag': 'http-in',
          'listen': '127.0.0.1',
          'port': settings.httpPort,
          'protocol': 'http',
          'settings': {
            'allowTransparent': false,
          },
        },
        {
          'tag': 'api-in',
          'listen': '127.0.0.1',
          'port': settings.apiPort,
          'protocol': 'dokodemo-door',
          'settings': {
            'address': '127.0.0.1',
          },
        },
      ],
      'outbounds': [
        ...proxyOutbounds,
        ...fragmentOutbounds,
        {
          'tag': 'direct',
          'protocol': 'freedom',
          'settings': <String, dynamic>{},
          'streamSettings': {
            'sockopt': {
              'domainStrategy': 'UseIPv4',
              'tcpFastOpen': settings.tcpFastOpen,
              'tcpNoDelay': true,
              'tcpKeepAliveIdle': 30,
              'tcpKeepAliveInterval': 15,
              'happyEyeballs': {
                'tryDelayMs': 250,
                'prioritizeIpv6': false,
                'interleave': 1,
                'maxConcurrentTry': 4,
              },
            },
          },
        },
        {
          'tag': 'block',
          'protocol': 'blackhole',
          'settings': {
            'response': {'type': 'http'},
          },
        },
      ],
      'routing': routing,
    };

    return pretty
        ? const JsonEncoder.withIndent('  ').convert(config)
        : jsonEncode(config);
  }

  /// Adds a freedom TLS-ClientHello fragment outbound for TCP-based proxy nodes
  /// when anti-DPI fragmentation is enabled ('soft' | 'strong'). Skips UDP/Hysteria2.
  static List<Map<String, dynamic>> _buildFragmentOutbounds(
    List<Map<String, dynamic>> proxyOutbounds,
    FlozSettings settings,
  ) {
    final mode = settings.fragmentMode.trim().toLowerCase();
    if (mode != 'soft' && mode != 'strong') return const [];
    var needTlsFrag = false;
    var needRealityFrag = false;
    for (final proxyOutbound in proxyOutbounds) {
      final proto = (proxyOutbound['protocol'] ?? '').toString().toLowerCase();
      if (proto == 'hysteria' || proto == 'hysteria2' || proto == 'wireguard') {
        continue;
      }
      final stream = proxyOutbound['streamSettings'];
      if (stream is! Map<String, dynamic>) continue;
      final net = (stream['network'] ?? 'tcp').toString().toLowerCase();
      if (net == 'hysteria' || net == 'quic' || net == 'kcp') continue;
      final sec = (stream['security'] ?? 'none').toString().toLowerCase();
      if (sec != 'tls' && sec != 'reality') continue;

      final sockopt = (stream['sockopt'] is Map<String, dynamic>)
          ? (stream['sockopt'] as Map<String, dynamic>)
          : <String, dynamic>{};
      if ((sockopt['dialerProxy'] ?? '').toString().isNotEmpty) continue;
      if (sec == 'reality') {
        // Xray-core v26 + REALITY stalls when packets='tlshello'; use '1-3' slice (v2rayNG fix).
        sockopt['dialerProxy'] = 'fragment-reality';
        needRealityFrag = true;
      } else {
        sockopt['dialerProxy'] = 'fragment';
        needTlsFrag = true;
      }
      stream['sockopt'] = sockopt;
    }
    if (!needTlsFrag && !needRealityFrag) return const [];

    final isStrong = mode == 'strong';
    final out = <Map<String, dynamic>>[];
    if (needTlsFrag) {
      out.add({
        'tag': 'fragment',
        'protocol': 'freedom',
        'settings': {
          'domainStrategy': 'UseIPv4',
          'fragment': {
            'packets': 'tlshello',
            'length': isStrong ? '1-3' : '10-20',
            'interval': isStrong ? '5-15' : '10-20',
          },
        },
        'streamSettings': {
          'sockopt': {
            'domainStrategy': 'UseIPv4',
            'tcpNoDelay': true,
            'tcpKeepAliveIdle': 30,
            'tcpKeepAliveInterval': 15,
          },
        },
      });
    }
    if (needRealityFrag) {
      out.add({
        'tag': 'fragment-reality',
        'protocol': 'freedom',
        'settings': {
          'domainStrategy': 'UseIPv4',
          'fragment': {
            'packets': '1-3',
            'length': isStrong ? '5-15' : '10-20',
            'interval': isStrong ? '5-10' : '10-20',
          },
        },
        'streamSettings': {
          'sockopt': {
            'domainStrategy': 'UseIPv4',
            'tcpNoDelay': true,
            'tcpKeepAliveIdle': 30,
            'tcpKeepAliveInterval': 15,
          },
        },
      });
    }
    return out;
  }

  static String _extractQueryParam(ServerNode node, String key) {
    final uri = Uri.tryParse(node.rawUri);
    if (uri == null) return '';
    return (uri.queryParameters[key] ?? '').trim();
  }

  static String _extractVlessEncryption(ServerNode node) {
    final enc = _extractQueryParam(node, 'encryption');
    return enc.isNotEmpty ? enc : 'none';
  }

  static Map<String, String> _extractTlsPins(ServerNode node) {
    String pcs = '';
    String vcn = '';
    final uriQ = Uri.tryParse(node.rawUri)?.queryParameters;
    if (uriQ != null && uriQ.isNotEmpty) {
      pcs = (uriQ['pcs'] ?? uriQ['pinSHA256'] ?? uriQ['pinsha256'] ?? '').trim();
      vcn = (uriQ['vcn'] ?? '').trim();
    } else if (node.rawUri.trimLeft().startsWith('{')) {
      try {
        final decoded = jsonDecode(node.rawUri);
        if (decoded is Map<String, dynamic>) {
          final stream = decoded['streamSettings'] as Map<String, dynamic>?;
          final tls = stream?['tlsSettings'] as Map<String, dynamic>?;
          final rawPcs = tls?['pinnedPeerCertSha256'];
          if (rawPcs is String) {
            pcs = rawPcs.trim();
          }
          vcn = (tls?['verifyPeerCertByName'] ?? '').toString().trim();
        }
      } catch (_) {}
    }
    if (pcs.contains(':')) {
      pcs = pcs.replaceAll(':', '').toLowerCase();
    }
    return {
      if (pcs.isNotEmpty) 'pcs': pcs,
      if (vcn.isNotEmpty) 'vcn': vcn,
    };
  }

  static Map<String, dynamic>? _buildFromRawJsonOutbound(
    ServerNode node,
    FlozSettings settings,
  ) {
    final raw = node.rawUri.trimLeft();
    if (!raw.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['protocol'] == null) return null;
      final out = jsonDecode(jsonEncode(decoded)) as Map<String, dynamic>;
      out['tag'] = 'proxy';
      // Xray-core v26.x removed allowInsecure; strip it so server-provided JSON never fails to start.
      final stream = out['streamSettings'];
      if (stream is Map<String, dynamic>) {
        final tls = stream['tlsSettings'];
        if (tls is Map<String, dynamic>) {
          tls.remove('allowInsecure');
          final rawFp = tls['fingerprint']?.toString() ?? '';
          if (rawFp.isNotEmpty || settings.tlsFingerprint != 'auto') {
            tls['fingerprint'] = _safeFingerprint(rawFp, override: settings.tlsFingerprint);
          }
        }
        final reality = stream['realitySettings'];
        if (reality is Map<String, dynamic>) {
          final rawFp = reality['fingerprint']?.toString() ?? '';
          if (rawFp.isNotEmpty || settings.tlsFingerprint != 'auto') {
            reality['fingerprint'] = _safeFingerprint(rawFp, override: settings.tlsFingerprint);
          }
        }
        // Mobile LTE/5G keep-alive & low-latency tuning (prevents silent carrier NAT drops).
        final net = (stream['network'] ?? 'tcp').toString().toLowerCase();
        if (net != 'hysteria' && net != 'quic') {
          final sockopt = (stream['sockopt'] is Map<String, dynamic>)
              ? (stream['sockopt'] as Map<String, dynamic>)
              : <String, dynamic>{};
          sockopt.putIfAbsent('domainStrategy', () => 'UseIPv4');
          sockopt.putIfAbsent('tcpNoDelay', () => true);
          sockopt.putIfAbsent('tcpKeepAliveIdle', () => 30);
          sockopt.putIfAbsent('tcpKeepAliveInterval', () => 15);
          stream['sockopt'] = sockopt;
        }
        // Migrate legacy hysteriaSettings obfs (salamander) into Xray v26 finalmask.udp.
        final hy = stream['hysteriaSettings'];
        if (hy is Map<String, dynamic>) {
          final obfsType = (hy['obfs'] ?? '').toString().trim().toLowerCase();
          final obfsPass = (hy['obfsPassword'] ?? hy['obfs-password'] ?? '').toString().trim();
          if (obfsType == 'salamander' && obfsPass.isNotEmpty) {
            hy.remove('obfs');
            hy.remove('obfsPassword');
            hy.remove('obfs-password');
            final existingFm = stream['finalmask'];
            final fm = existingFm is Map<String, dynamic> ? existingFm : <String, dynamic>{};
            fm.putIfAbsent(
              'udp',
              () => [
                {
                  'type': 'salamander',
                  'settings': {'password': obfsPass},
                },
              ],
            );
            stream['finalmask'] = fm;
          }
          // Apply optional user Hysteria2 Brutal speed profile when node omits up/down
          if (settings.hy2UpMbps > 0) {
            hy.putIfAbsent('up', () => '${settings.hy2UpMbps} mbps');
          }
          if (settings.hy2DownMbps > 0) {
            hy.putIfAbsent('down', () => '${settings.hy2DownMbps} mbps');
          }
        }
      }
      return out;
    } catch (_) {
      return null;
    }
  }

  /// Builds a single Xray outbound JSON string (used by native URL-test).
  static String buildOutboundJson(ServerNode node, FlozSettings settings) =>
      jsonEncode(_buildOutbound(node, settings));

  static Map<String, dynamic> _buildOutbound(
    ServerNode node,
    FlozSettings settings,
  ) {
    // Preserve exact server-provided Xray JSON outbounds (xhttp extra/mode, ws headers,
    // grpc tuning, hysteria settings, reality keys, encryption, etc.) verbatim!
    final rawOutbound = _buildFromRawJsonOutbound(node, settings);
    if (rawOutbound != null) return rawOutbound;

    final net = node.network.toLowerCase();
    final sec = node.security.toLowerCase();
    final isVision = node.flow.toLowerCase().contains('vision');
    final tlsPins = _extractTlsPins(node);

    final streamSettings = <String, dynamic>{
      'network': net == 'quic' ? 'tcp' : net,
      'security': sec == 'aead' ? 'none' : sec,
      'sockopt': {
        'domainStrategy': 'UseIPv4',
        'tcpNoDelay': true,
        'tcpKeepAliveIdle': 30,
        'tcpKeepAliveInterval': 15,
      },
    };

    if (sec == 'reality') {
      streamSettings['realitySettings'] = {
        'fingerprint': _safeFingerprint(node.fingerprint, override: settings.tlsFingerprint),
        'serverName': node.sni.isEmpty ? node.host : node.sni,
        'publicKey': node.publicKey,
        'shortId': node.shortId,
        if (node.spiderX.isNotEmpty) 'spiderX': node.spiderX,
        if (_extractQueryParam(node, 'pqv').isNotEmpty) 'mldsa65Verify': _extractQueryParam(node, 'pqv'),
      };
    } else if (sec == 'tls') {
      streamSettings['tlsSettings'] = {
        'serverName': node.sni.isEmpty ? node.host : node.sni,
        'fingerprint': _safeFingerprint(node.fingerprint, override: settings.tlsFingerprint),
        if (node.alpn.isNotEmpty)
          'alpn': node.alpn.split(',').map((e) => e.trim()).toList(),
        if (tlsPins.containsKey('pcs'))
          'pinnedPeerCertSha256': tlsPins['pcs'],
        if (tlsPins.containsKey('vcn'))
          'verifyPeerCertByName': tlsPins['vcn'],
      };
    }

    if (net == 'ws') {
      streamSettings['wsSettings'] = {
        'path': node.path.isEmpty ? '/' : node.path,
        if (node.hostHeader.isNotEmpty) 'host': node.hostHeader,
      };
    } else if (net == 'grpc') {
      final wantsMulti = node.rawUri.contains('mode=multi') ||
          node.rawUri.contains('"multiMode":true') ||
          node.rawUri.contains('"multiMode": true');
      streamSettings['grpcSettings'] = {
        'serviceName': node.serviceName,
        'multiMode': wantsMulti,
        if (node.hostHeader.isNotEmpty) 'authority': node.hostHeader,
      };
    } else if (net == 'xhttp' || net == 'splithttp') {
      streamSettings['network'] = 'xhttp';
      streamSettings['xhttpSettings'] = {
        'path': node.path.isEmpty ? '/' : node.path,
        if (node.hostHeader.isNotEmpty) 'host': node.hostHeader,
      };
    }

    final mux = <String, dynamic>{
      // Never enable Mux with XTLS-Vision, xhttp, grpc, or hysteria.
      'enabled': settings.muxEnabled &&
          !isVision &&
          net != 'xhttp' &&
          net != 'splithttp' &&
          net != 'grpc' &&
          node.protocol == ProxyProtocol.vless,
      'concurrency': 8,
    };

    // Xray-core v26.x migrated VLESS/VMess/Trojan/Shadowsocks outbounds to flat settings
    // (removing legacy "vnext" and "servers" arrays).
    switch (node.protocol) {
      case ProxyProtocol.vless:
        return {
          'tag': 'proxy',
          'protocol': 'vless',
          'settings': {
            'address': node.host,
            'port': node.port,
            'id': node.uuidOrPass,
            'encryption': _extractVlessEncryption(node),
            if (node.flow.isNotEmpty) 'flow': node.flow,
          },
          'streamSettings': streamSettings,
          'mux': mux,
        };
      case ProxyProtocol.vmess:
        return {
          'tag': 'proxy',
          'protocol': 'vmess',
          'settings': {
            'address': node.host,
            'port': node.port,
            'id': node.uuidOrPass,
            'security': 'auto',
          },
          'streamSettings': streamSettings,
          'mux': {'enabled': settings.muxEnabled, 'concurrency': 8},
        };
      case ProxyProtocol.trojan:
        return {
          'tag': 'proxy',
          'protocol': 'trojan',
          'settings': {
            'address': node.host,
            'port': node.port,
            'password': node.uuidOrPass,
          },
          'streamSettings': streamSettings,
        };
      case ProxyProtocol.shadowsocks:
        return {
          'tag': 'proxy',
          'protocol': 'shadowsocks',
          'settings': {
            'address': node.host,
            'port': node.port,
            'method': node.cipher.isEmpty ? 'aes-256-gcm' : node.cipher,
            'password': node.uuidOrPass,
          },
          'streamSettings': {
            'sockopt': {
              'tcpFastOpen': settings.tcpFastOpen,
              'tcpNoDelay': true,
              'tcpKeepAliveIdle': 30,
              'tcpKeepAliveInterval': 15,
            },
          },
        };
      case ProxyProtocol.hysteria2:
        final q = Uri.tryParse(node.rawUri)?.queryParameters ?? const {};
        var up = (q['up'] ?? q['upmbps'] ?? '').trim();
        var down = (q['down'] ?? q['downmbps'] ?? '').trim();
        final obfsType = (q['obfs'] ?? '').trim().toLowerCase();
        final obfsPass = (q['obfs-password'] ?? q['obfsPassword'] ?? '').trim();
        final mport = (q['mport'] ?? q['ports'] ?? '').trim();
        final hopInterval = (q['hopInterval'] ?? q['interval'] ?? '30').trim();
        var auth = node.uuidOrPass;
        if (node.rawUri.trimLeft().startsWith('{')) {
          try {
            final decoded = jsonDecode(node.rawUri);
            if (decoded is Map<String, dynamic>) {
              final stream = decoded['streamSettings'] as Map<String, dynamic>?;
              final hy = stream?['hysteriaSettings'] as Map<String, dynamic>?;
              if (up.isEmpty && hy?['up'] != null) up = hy!['up'].toString().trim();
              if (down.isEmpty && hy?['down'] != null) down = hy!['down'].toString().trim();
              if (auth.isEmpty && hy?['auth'] != null) auth = hy!['auth'].toString().trim();
            }
          } catch (_) {}
        }
        // Optional Hysteria2 Brutal speed hints from user settings when node omits them
        if (up.isEmpty && settings.hy2UpMbps > 0) {
          up = '${settings.hy2UpMbps} mbps';
        }
        if (down.isEmpty && settings.hy2DownMbps > 0) {
          down = '${settings.hy2DownMbps} mbps';
        }
        // Xray-core v26.x removed allowInsecure; use pinnedPeerCertSha256 (pcs/pinSHA256)
        // and verifyPeerCertByName (vcn) when supplied by the subscription URI or JSON.
        final upFmt = up.isNotEmpty ? (up.contains(' ') ? up : '$up mbps') : '';
        final downFmt = down.isNotEmpty ? (down.contains(' ') ? down : '$down mbps') : '';
        final udpMasks = <Map<String, dynamic>>[
          if (obfsType == 'salamander' && obfsPass.isNotEmpty)
            {
              'type': 'salamander',
              'settings': {'password': obfsPass},
            },
          if (mport.isNotEmpty)
            {
              'type': 'udphop',
              'settings': {
                'remotePorts': mport,
                'interval': hopInterval.isNotEmpty ? hopInterval : '30',
              },
            },
        ];
        final quicParams = <String, dynamic>{
          if (upFmt.isNotEmpty || downFmt.isNotEmpty) 'congestion': 'brutal',
          if (upFmt.isNotEmpty) 'brutalUp': upFmt,
          if (downFmt.isNotEmpty) 'brutalDown': downFmt,
        };
        final finalmask = <String, dynamic>{
          if (udpMasks.isNotEmpty) 'udp': udpMasks,
          if (quicParams.isNotEmpty) 'quicParams': quicParams,
        };
        return {
          'tag': 'proxy',
          'protocol': 'hysteria',
          'settings': {
            'version': 2,
            'address': node.host,
            'port': node.port,
          },
          'streamSettings': {
            'network': 'hysteria',
            'security': 'tls',
            'hysteriaSettings': {
              'version': 2,
              'auth': auth,
              if (upFmt.isNotEmpty) 'up': upFmt,
              if (downFmt.isNotEmpty) 'down': downFmt,
            },
            'tlsSettings': {
              'serverName': node.sni.isEmpty ? node.host : node.sni,
              'alpn': node.alpn.isNotEmpty
                  ? node.alpn.split(',').map((e) => e.trim()).toList()
                  : ['h3'],
              if (tlsPins.containsKey('pcs'))
                'pinnedPeerCertSha256': tlsPins['pcs'],
              if (tlsPins.containsKey('vcn'))
                'verifyPeerCertByName': tlsPins['vcn'],
            },
            if (finalmask.isNotEmpty) 'finalmask': finalmask,
          },
        };
    }
  }
}

class XrayJsonParser {
  static int _seq = 0;

  static bool looksLikeXrayJson(String raw) {
    final t = raw.trim();
    return (t.startsWith('{') || t.startsWith('[')) &&
        t.contains('"outbounds"') &&
        (t.contains('"protocol"') || t.contains('"vnext"') || t.contains('"servers"'));
  }

  static int _parsePort(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse((v ?? '').toString()) ?? 443;
  }

  static List<ServerNode> parse(String raw, {String group = 'Xray JSON'}) {
    final nodes = <ServerNode>[];
    try {
      final decoded = jsonDecode(raw);
      final configs = <Map<String, dynamic>>[];
      if (decoded is Map<String, dynamic>) {
        configs.add(decoded);
      } else if (decoded is List) {
        for (final entry in decoded) {
          if (entry is Map<String, dynamic>) configs.add(entry);
        }
      } else {
        return nodes;
      }

      for (final cfg in configs) {
        final outbounds = cfg['outbounds'];
        if (outbounds is! List) continue;
        final remarks = (cfg['remarks'] ?? '').toString().trim();
        for (final item in outbounds) {
          if (item is! Map<String, dynamic>) continue;
          final proto = (item['protocol'] ?? '').toString().toLowerCase();
          if (proto == 'freedom' ||
              proto == 'blackhole' ||
              proto == 'dns' ||
              proto == 'loopback') {
            continue;
          }
          final rawTag = (item['tag'] ?? '').toString().trim();
          final tag = (remarks.isNotEmpty &&
                  (rawTag.isEmpty || rawTag.toLowerCase() == 'proxy'))
              ? remarks
              : (rawTag.isNotEmpty ? rawTag : proto.toUpperCase());
          // Skip visual section-divider entries from subscription payloads (e.g. "🔻 Свежие Резервы 🔻").
          final lowTag = tag.toLowerCase();
          if (tag.contains('🔻') || lowTag.contains('свежие резервы')) {
            continue;
          }
          final settings = item['settings'] as Map<String, dynamic>? ?? {};
          final stream = item['streamSettings'] as Map<String, dynamic>? ?? {};
          final reality = stream['realitySettings'] as Map<String, dynamic>? ?? {};
          final tls = stream['tlsSettings'] as Map<String, dynamic>? ?? {};
          final net = (stream['network'] ?? (proto.contains('hysteria') ? 'hysteria' : 'tcp'))
              .toString();
          final sec = (stream['security'] ?? (proto.contains('hysteria') ? 'tls' : 'none'))
              .toString();

          String host = '';
          int port = 443;
          String uuidOrPass = '';
          String flow = '';
          String cipher = '';

          if ((proto == 'vless' || proto == 'vmess') && settings['vnext'] is List) {
            final vnext = (settings['vnext'] as List).firstOrNull as Map<String, dynamic>?;
            if (vnext == null) continue;
            host = (vnext['address'] ?? vnext['server'] ?? '').toString();
            port = _parsePort(vnext['port']);
            final user = (vnext['users'] as List?)?.firstOrNull as Map<String, dynamic>?;
            uuidOrPass = (user?['id'] ?? '').toString();
            flow = (user?['flow'] ?? '').toString();
          } else if ((proto == 'trojan' || proto == 'shadowsocks' || proto.contains('hysteria')) &&
              settings['servers'] is List) {
            final srv = (settings['servers'] as List).firstOrNull as Map<String, dynamic>?;
            if (srv == null) continue;
            host = (srv['address'] ?? srv['server'] ?? '').toString();
            port = _parsePort(srv['port']);
            uuidOrPass = (srv['password'] ?? srv['auth'] ?? '').toString();
            cipher = (srv['method'] ?? '').toString();
          } else if (settings['address'] != null || settings['server'] != null) {
            // Support Xray-core v26.x flat outbound settings format (incl. hysteria v2)
            host = (settings['address'] ?? settings['server'] ?? '').toString();
            port = _parsePort(settings['port']);
            uuidOrPass = (settings['id'] ?? settings['password'] ?? settings['auth'] ?? '').toString();
            flow = (settings['flow'] ?? '').toString();
            cipher = (settings['method'] ?? '').toString();
          }
          if (host.isEmpty) continue;
          final ws = stream['wsSettings'] as Map<String, dynamic>? ?? {};
          final wsHeaders = ws['headers'] as Map<String, dynamic>? ?? {};
          final grpc = stream['grpcSettings'] as Map<String, dynamic>? ?? {};
          final xhttp = stream['xhttpSettings'] as Map<String, dynamic>? ?? {};
          final hysteria = stream['hysteriaSettings'] as Map<String, dynamic>? ?? {};
          if (uuidOrPass.isEmpty && hysteria['auth'] != null) {
            uuidOrPass = hysteria['auth'].toString();
          }
          final rawAlpn = tls['alpn'];
          final alpnStr = rawAlpn is List
              ? rawAlpn.map((e) => e.toString()).join(',')
              : (rawAlpn ?? '').toString();
          final pathVal = (ws['path'] ?? xhttp['path'] ?? '').toString();
          final hostHeaderVal = (ws['host'] ??
                  wsHeaders['Host'] ??
                  wsHeaders['host'] ??
                  xhttp['host'] ??
                  grpc['authority'] ??
                  '')
              .toString();
          final serviceNameVal = (grpc['serviceName'] ?? '').toString();
          final publicKey = (reality['publicKey'] ?? reality['password'] ?? '').toString();
          _seq += 1;
          nodes.add(
            ServerNode(
              id: 'xray_${DateTime.now().microsecondsSinceEpoch}_$_seq',
              name: tag,
              protocol: ProxyProtocol.fromString(proto),
              host: host,
              port: port,
              rawUri: jsonEncode(item),
              group: group,
              country: _guessCountry(tag, host),
              network: net,
              security: sec,
              sni: (reality['serverName'] ?? tls['serverName'] ?? '').toString(),
              uuidOrPass: uuidOrPass,
              flow: flow,
              publicKey: publicKey,
              shortId: (reality['shortId'] ?? '').toString(),
              fingerprint: (reality['fingerprint'] ?? tls['fingerprint'] ?? 'chrome').toString(),
              spiderX: (reality['spiderX'] ?? '').toString(),
              path: pathVal,
              hostHeader: hostHeaderVal,
              serviceName: serviceNameVal,
              alpn: alpnStr,
              cipher: cipher,
            ),
          );
        }
      }
    } catch (_) {}
    return nodes;
  }

  static String _guessCountry(String name, String host) =>
      CountryDetector.detect(name, host);
}
