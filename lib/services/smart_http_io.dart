import 'dart:convert';
import 'dart:io';

import 'native_status_bridge.dart';

/// Fetches text/JSON over HTTPS, routing through local Xray HTTP proxy (127.0.0.1:httpProxyPort)
/// first when FlozVPN's VpnService is active (because addDisallowedApplication excludes app traffic
/// from TUN), with automatic fallback to direct connection.
Future<String?> smartGetStringImpl(
  String url, {
  Map<String, String> headers = const {},
  Duration timeout = const Duration(seconds: 8),
  int httpProxyPort = 10809,
}) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return null;
  }

  final vpnOn = NativeStatusBridge.isSupported && await NativeStatusBridge.isVpnRunning();
  final attempts = vpnOn ? <bool>[true, false] : <bool>[false];

  for (final useProxy in attempts) {
    final client = HttpClient()..connectionTimeout = timeout;
    if (useProxy) {
      client.findProxy = (_) => 'PROXY 127.0.0.1:$httpProxyPort';
    }
    try {
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set(HttpHeaders.userAgentHeader, 'FlozVPN/0.23');
      headers.forEach((k, v) => req.headers.set(k, v));
      final res = await req.close().timeout(timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        continue;
      }
      final bytes = await res.fold<List<int>>(
        <int>[],
        (acc, chunk) => acc..addAll(chunk),
      ).timeout(timeout);
      return utf8.decode(bytes);
    } catch (_) {
      // Try next strategy (proxy -> direct)
    } finally {
      client.close(force: true);
    }
  }
  return null;
}
