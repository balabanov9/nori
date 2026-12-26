import 'dart:convert';

import '../models/floz_models.dart';
import 'country_detector.dart';
import 'clash_yaml_parser.dart';
import 'xray_config.dart';

class LinkParser {
  static int _seq = 0;

  static String _nextId(String prefix) {
    _seq += 1;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_seq';
  }

  static String _decodeBase64Loose(String input) {
    final clean = input.trim().replaceAll('-', '+').replaceAll('_', '/');
    final rem = clean.length % 4;
    final padded = rem == 0 ? clean : clean + ('=' * (4 - rem));
    return utf8.decode(base64Decode(padded), allowMalformed: true);
  }

  static String guessCountry(String name, String host) =>
      CountryDetector.detect(name, host);

  /// Auto-detects Xray JSON configs, base64 subscription lists, or raw URI links.
  static List<ServerNode> parseMany(String raw, {String group = 'Nori'}) {
    var body = raw.trim();
    if (body.isEmpty) return [];

    if (XrayJsonParser.looksLikeXrayJson(body)) {
      return XrayJsonParser.parse(body, group: group);
    }
    if (ClashYamlParser.looksLikeClashYaml(body)) {
      return ClashYamlParser.parse(body, group: group);
    }

    if (!body.contains('://')) {
      try {
        final decoded = _decodeBase64Loose(body);
        if (XrayJsonParser.looksLikeXrayJson(decoded)) {
          return XrayJsonParser.parse(decoded, group: group);
        }
        if (ClashYamlParser.looksLikeClashYaml(decoded)) {
          return ClashYamlParser.parse(decoded, group: group);
        }
        if (decoded.contains('://')) {
          body = decoded;
        }
      } catch (_) {}
    }

    final nodes = <ServerNode>[];
    for (final line in body.split(RegExp(r'\r?\n'))) {
      final t = line.trim();
      if (t.isEmpty || t.startsWith('#')) continue;
      final node = parseSingle(t, group: group);
      if (node != null) nodes.add(node);
    }
    return nodes;
  }

  static ServerNode? parseSingle(String raw, {String group = 'Вручную'}) {
    final s = raw.trim();
    if (s.startsWith('vless://')) return _parseStandard(s, ProxyProtocol.vless, group);
    if (s.startsWith('trojan://')) return _parseStandard(s, ProxyProtocol.trojan, group);
    if (s.startsWith('hy2://') || s.startsWith('hysteria2://')) {
      return _parseStandard(s, ProxyProtocol.hysteria2, group);
    }
    if (s.startsWith('vmess://')) return _parseVmess(s, group);
    if (s.startsWith('ss://')) return _parseShadowsocks(s, group);
    return null;
  }

  static ServerNode? _parseStandard(
    String raw,
    ProxyProtocol protocol,
    String group,
  ) {
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) return null;
    final port = uri.hasPort ? uri.port : 443;
    final label = uri.fragment.isNotEmpty
        ? Uri.decodeComponent(uri.fragment).trim()
        : '${protocol.label} ${uri.host}';
    final q = uri.queryParameters;
    return ServerNode(
      id: _nextId(protocol.name),
      name: label.isEmpty ? uri.host : label,
      protocol: protocol,
      host: uri.host,
      port: port,
      rawUri: raw,
      group: group,
      country: guessCountry(label, uri.host),
      network: q['type'] ?? (protocol == ProxyProtocol.hysteria2 ? 'hysteria' : 'tcp'),
      security: q['security'] ?? (protocol == ProxyProtocol.vless ? 'reality' : 'tls'),
      sni: q['sni'] ?? '',
      uuidOrPass: uri.userInfo,
      flow: q['flow'] ?? '',
      publicKey: q['pbk'] ?? '',
      shortId: q['sid'] ?? '',
      fingerprint: q['fp'] ?? 'chrome',
      spiderX: q['spx'] ?? '',
      path: q['path'] ?? '',
      hostHeader: q['host'] ?? q['authority'] ?? '',
      serviceName: q['serviceName'] ?? q['service'] ?? '',
      alpn: q['alpn'] ?? (protocol == ProxyProtocol.hysteria2 ? 'h3' : ''),
    );
  }

  static ServerNode? _parseVmess(String raw, String group) {
    try {
      final map = jsonDecode(_decodeBase64Loose(raw.substring(8))) as Map<String, dynamic>;
      final host = (map['add'] ?? '').toString().trim();
      final port = int.tryParse((map['port'] ?? '443').toString()) ?? 443;
      if (host.isEmpty) return null;
      final name = (map['ps'] ?? 'VMESS $host').toString().trim();
      return ServerNode(
        id: _nextId('vmess'),
        name: name.isEmpty ? 'VMESS $host' : name,
        protocol: ProxyProtocol.vmess,
        host: host,
        port: port,
        rawUri: raw,
        group: group,
        country: guessCountry(name, host),
        network: (map['net'] ?? 'ws').toString(),
        security: ((map['tls'] ?? '').toString().isEmpty) ? 'none' : map['tls'].toString(),
        sni: (map['sni'] ?? '').toString(),
        uuidOrPass: (map['id'] ?? '').toString(),
        path: (map['path'] ?? '').toString(),
        hostHeader: (map['host'] ?? '').toString(),
        fingerprint: (map['fp'] ?? 'chrome').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  static ServerNode? _parseShadowsocks(String raw, String group) {
    try {
      var body = raw.substring(5);
      var name = '';
      final hashIdx = body.indexOf('#');
      if (hashIdx != -1) {
        name = Uri.decodeComponent(body.substring(hashIdx + 1)).trim();
        body = body.substring(0, hashIdx);
      }
      final qIdx = body.indexOf('?');
      if (qIdx != -1) body = body.substring(0, qIdx);

      String userInfo = '';
      String hostPort;
      if (body.contains('@')) {
        final parts = body.split('@');
        hostPort = parts.last;
        try {
          userInfo = _decodeBase64Loose(parts.first);
        } catch (_) {
          userInfo = parts.first;
        }
      } else {
        final dec = _decodeBase64Loose(body);
        if (!dec.contains('@')) return null;
        final parts = dec.split('@');
        userInfo = parts.first;
        hostPort = parts.last;
      }

      String cipher = 'aes-256-gcm';
      String pass = '';
      if (userInfo.contains(':')) {
        final ci = userInfo.indexOf(':');
        cipher = userInfo.substring(0, ci);
        pass = userInfo.substring(ci + 1);
      }
      final uri = Uri.tryParse('ss://$hostPort');
      if (uri == null || uri.host.isEmpty) return null;
      final port = uri.hasPort ? uri.port : 8388;
      final label = name.isEmpty ? 'SS ${uri.host}' : name;
      return ServerNode(
        id: _nextId('ss'),
        name: label,
        protocol: ProxyProtocol.shadowsocks,
        host: uri.host,
        port: port,
        rawUri: raw,
        group: group,
        country: guessCountry(label, uri.host),
        network: 'tcp',
        security: 'aead',
        cipher: cipher,
        uuidOrPass: pass,
      );
    } catch (_) {
      return null;
    }
  }
}
