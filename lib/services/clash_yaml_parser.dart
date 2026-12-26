import 'package:yaml/yaml.dart';

import '../models/floz_models.dart';
import 'country_detector.dart';

/// Parses Clash / Mihomo YAML subscriptions (`proxies:` list) into [ServerNode]s.
class ClashYamlParser {
  static int _seq = 0;

  static String _nextId(String prefix) {
    _seq += 1;
    return '${prefix}_yaml_${DateTime.now().microsecondsSinceEpoch}_$_seq';
  }

  static bool looksLikeClashYaml(String raw) {
    final t = raw.trimLeft();
    if (t.isEmpty || t.startsWith('{') || t.startsWith('[')) return false;
    return RegExp(r'^proxies\s*:', multiLine: true).hasMatch(t);
  }

  static List<ServerNode> parse(String raw, {String group = 'Nori'}) {
    if (!looksLikeClashYaml(raw)) return const [];
    dynamic doc;
    try {
      doc = loadYaml(raw);
    } catch (_) {
      return const [];
    }
    if (doc is! YamlMap) return const [];
    final proxies = doc['proxies'];
    if (proxies is! YamlList) return const [];

    final out = <ServerNode>[];
    for (final item in proxies) {
      if (item is! YamlMap) continue;
      final node = _parseProxy(item, group);
      if (node != null) out.add(node);
    }
    return out;
  }

  static String _str(dynamic v) => v == null ? '' : v.toString().trim();

  static int _int(dynamic v, [int fallback = 443]) {
    if (v is int) return v;
    return int.tryParse(_str(v)) ?? fallback;
  }

  static ServerNode? _parseProxy(YamlMap m, String group) {
    final type = _str(m['type']).toLowerCase();
    final server = _str(m['server']);
    if (server.isEmpty) return null;
    final port = _int(m['port'], 443);
    final name = _str(m['name']).isNotEmpty ? _str(m['name']) : '$type $server';
    final country = CountryDetector.detect(name, server);

    ProxyProtocol? protocol;
    String uuidOrPass = '';
    String network = _str(m['network']).toLowerCase();
    String security = '';
    String sni = _str(m['servername']).isNotEmpty
        ? _str(m['servername'])
        : _str(m['sni']);
    String flow = _str(m['flow']);
    String publicKey = '';
    String shortId = '';
    String fingerprint = _str(m['client-fingerprint']).isNotEmpty
        ? _str(m['client-fingerprint'])
        : 'chrome';
    String path = '';
    String hostHeader = '';
    String serviceName = '';
    String alpn = '';
    String cipher = _str(m['cipher']);

    final alpnRaw = m['alpn'];
    if (alpnRaw is YamlList) {
      alpn = alpnRaw.map(_str).where((e) => e.isNotEmpty).join(',');
    } else if (alpnRaw != null) {
      alpn = _str(alpnRaw);
    }

    final reality = m['reality-opts'];
    if (reality is YamlMap) {
      publicKey = _str(reality['public-key']);
      shortId = _str(reality['short-id']);
    }

    final wsOpts = m['ws-opts'];
    if (wsOpts is YamlMap) {
      path = _str(wsOpts['path']);
      final headers = wsOpts['headers'];
      if (headers is YamlMap) {
        hostHeader = _str(headers['Host']).isNotEmpty
            ? _str(headers['Host'])
            : _str(headers['host']);
      }
    }

    final grpcOpts = m['grpc-opts'];
    if (grpcOpts is YamlMap) {
      serviceName = _str(grpcOpts['grpc-service-name']);
    }

    switch (type) {
      case 'vless':
        protocol = ProxyProtocol.vless;
        uuidOrPass = _str(m['uuid']);
        if (network.isEmpty) network = 'tcp';
        if (publicKey.isNotEmpty) {
          security = 'reality';
        } else if (m['tls'] == true) {
          security = 'tls';
        } else {
          security = 'none';
        }
        break;
      case 'vmess':
        protocol = ProxyProtocol.vmess;
        uuidOrPass = _str(m['uuid']);
        if (network.isEmpty) network = 'tcp';
        security = m['tls'] == true ? 'tls' : 'none';
        if (cipher.isEmpty) cipher = 'auto';
        break;
      case 'trojan':
        protocol = ProxyProtocol.trojan;
        uuidOrPass = _str(m['password']);
        if (network.isEmpty) network = 'tcp';
        security = 'tls';
        break;
      case 'ss':
      case 'shadowsocks':
        protocol = ProxyProtocol.shadowsocks;
        uuidOrPass = _str(m['password']);
        if (network.isEmpty) network = 'tcp';
        security = 'aead';
        if (cipher.isEmpty) cipher = 'aes-256-gcm';
        break;
      case 'hysteria2':
      case 'hy2':
        protocol = ProxyProtocol.hysteria2;
        uuidOrPass = _str(m['password']);
        network = 'hysteria';
        security = 'tls';
        if (alpn.isEmpty) alpn = 'h3';
        break;
      default:
        return null;
    }

    if (uuidOrPass.isEmpty) return null;

    return ServerNode(
      id: _nextId(protocol.name),
      name: name,
      protocol: protocol,
      host: server,
      port: port,
      rawUri: '${protocol.name}://$server:$port#$name',
      group: group,
      country: country,
      network: network,
      security: security,
      sni: sni,
      uuidOrPass: uuidOrPass,
      flow: flow,
      publicKey: publicKey,
      shortId: shortId,
      fingerprint: fingerprint,
      path: path,
      hostHeader: hostHeader,
      serviceName: serviceName,
      alpn: alpn,
      cipher: cipher,
    );
  }
}
