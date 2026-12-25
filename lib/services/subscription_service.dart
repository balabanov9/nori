import 'dart:convert';

import '../models/floz_models.dart';
import 'error_reporter.dart';
import 'link_parser.dart';
import 'native_status_bridge.dart';
import 'smart_http_stub.dart'
    if (dart.library.io) 'smart_http_io.dart' as smart_http;

class SubscriptionResult {
  SubscriptionResult({
    required this.nodes,
    required this.usedBytes,
    required this.totalBytes,
    required this.expireAt,
    this.profileTitle,
    this.announce = '',
    this.updateIntervalHours = 12,
  });

  final List<ServerNode> nodes;
  final int usedBytes;
  final int totalBytes;
  final DateTime? expireAt;
  final String? profileTitle;
  final String announce;
  final int updateIntervalHours;
}

class SubscriptionService {
  static String _decodeHeaderText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.toLowerCase().startsWith('base64:')) {
      try {
        final b64 = trimmed.substring(7).trim();
        final padded = b64 + '=' * ((4 - b64.length % 4) % 4);
        return utf8.decode(base64Decode(padded), allowMalformed: true).trim();
      } catch (_) {}
    }
    return trimmed;
  }

  static String? _decodeProfileTitle(Map<String, String> headers) {
    final raw = headers['profile-title']?.trim() ?? '';
    if (raw.isNotEmpty) {
      if (raw.toLowerCase().startsWith('base64:')) {
        try {
          final b64 = raw.substring(7).trim();
          final decoded = utf8.decode(base64Decode(b64), allowMalformed: true).trim();
          if (decoded.isNotEmpty) return decoded;
        } catch (_) {}
      } else {
        return raw;
      }
    }
    final cd = headers['content-disposition'] ?? '';
    final m = RegExp(r'filename="?([^";]+)"?', caseSensitive: false).firstMatch(cd);
    if (m != null) {
      final name = m.group(1)?.trim();
      if (name != null && name.isNotEmpty) return Uri.decodeComponent(name);
    }
    return null;
  }

  /// Fetches an Xray / VLESS subscription URL.
  /// Routes through Xray's local HTTP proxy automatically when Android VPN is active
  /// (with direct fallback), reads `profile-title` + `subscription-userinfo`, and sends HWID headers.
  static Future<SubscriptionResult> fetch(
    String url, {
    required String group,
    required String hwid,
    bool sendHwid = true,
    bool preferGroup = false,
    int httpProxyPort = 10809,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const FormatException('Некорректная ссылка подписки');
    }

    final dev = sendHwid
        ? await NativeStatusBridge.getSubscriptionDeviceInfo()
        : const <String, String>{};
    final deviceOs = dev['deviceOs'] ?? '';
    final osVer = dev['osVersion'] ?? '';
    final deviceModel = dev['deviceModel'] ?? '';
    final androidId = dev['androidId'] ?? '';
    final effectiveHwid = androidId.isNotEmpty ? androidId : hwid;

    final userAgent = (sendHwid && deviceOs.isNotEmpty && deviceModel.isNotEmpty)
        ? 'Nori/${FlozAppInfo.version} ($deviceOs $osVer; $deviceModel)'
        : 'Nori/${FlozAppInfo.version}';

    final headers = <String, String>{
      'User-Agent': userAgent,
      if (sendHwid && effectiveHwid.isNotEmpty) 'x-hwid': effectiveHwid,
      if (sendHwid && deviceOs.isNotEmpty) 'x-device-os': deviceOs,
      if (sendHwid && osVer.isNotEmpty) 'x-ver-os': osVer,
      if (sendHwid && deviceModel.isNotEmpty) 'x-device-model': deviceModel,
    };

    final res = await smart_http.smartGetResponseImpl(
      uri,
      headers: headers,
      timeout: const Duration(seconds: 15),
      httpProxyPort: httpProxyPort,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Сервер ответил HTTP ${res.statusCode}');
    }

    int upload = 0;
    int download = 0;
    int total = 0;
    DateTime? expireAt;
    final info = res.headers['subscription-userinfo'] ?? '';
    for (final part in info.split(';')) {
      final kv = part.trim().split('=');
      if (kv.length != 2) continue;
      final k = kv[0].trim().toLowerCase();
      final v = int.tryParse(kv[1].trim()) ?? 0;
      if (k == 'upload') upload = v;
      if (k == 'download') download = v;
      if (k == 'total') total = v;
      if (k == 'expire' && v > 0) {
        expireAt = DateTime.fromMillisecondsSinceEpoch(v * 1000);
      }
    }

    final profileTitle = _decodeProfileTitle(res.headers);
    final announce = _decodeHeaderText(res.headers['announce'] ?? '');
    final intervalRaw = int.tryParse((res.headers['profile-update-interval'] ?? '').trim());
    final updateIntervalHours = (intervalRaw != null && intervalRaw > 0) ? intervalRaw.clamp(1, 168) : 12;
    final effectiveGroup = (preferGroup && group.trim().isNotEmpty)
        ? group.trim()
        : (profileTitle ?? group);
    final nodes = LinkParser.parseMany(res.body, group: effectiveGroup);
    return SubscriptionResult(
      nodes: nodes,
      usedBytes: upload + download,
      totalBytes: total,
      expireAt: expireAt,
      profileTitle: profileTitle,
      announce: announce,
      updateIntervalHours: updateIntervalHours,
    );
  }
}
