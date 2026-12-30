import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'native_status_bridge.dart';

class SmartHttpResponse {
  const SmartHttpResponse({
    required this.statusCode,
    required this.headers,
    required this.body,
  });

  final int statusCode;
  final Map<String, String> headers;
  final String body;
}

Future<SmartHttpResponse> _viaLocalProxy({
  required String method,
  required Uri uri,
  required Map<String, String> headers,
  String? body,
  required Duration timeout,
  String proxyHost = '127.0.0.1',
  required int httpProxyPort,
  String proxyUser = '',
  String proxyPass = '',
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  client.findProxy = (_) => 'PROXY $proxyHost:$httpProxyPort';
  if (proxyUser.isNotEmpty && proxyPass.isNotEmpty) {
    client.addProxyCredentials(
      proxyHost,
      httpProxyPort,
      '',
      HttpClientBasicCredentials(proxyUser, proxyPass),
    );
    client.authenticateProxy = (host, port, scheme, realm) async {
      client.addProxyCredentials(
        host,
        port,
        realm ?? '',
        HttpClientBasicCredentials(proxyUser, proxyPass),
      );
      return true;
    };
  }
  try {
    final HttpClientRequest req = method == 'POST'
        ? await client.postUrl(uri).timeout(timeout)
        : await client.getUrl(uri).timeout(timeout);
    headers.forEach((k, v) => req.headers.set(k, v));
    if (body != null) {
      final bytes = utf8.encode(body);
      req.headers.set(HttpHeaders.contentLengthHeader, bytes.length.toString());
      req.add(bytes);
    }
    final res = await req.close().timeout(timeout);
    final respBytes = await res
        .fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk))
        .timeout(timeout);
    final respHeaders = <String, String>{};
    res.headers.forEach((name, values) {
      if (values.isNotEmpty) {
        respHeaders[name.toLowerCase()] = values.join(', ');
      }
    });
    return SmartHttpResponse(
      statusCode: res.statusCode,
      headers: respHeaders,
      body: utf8.decode(respBytes, allowMalformed: true),
    );
  } finally {
    client.close(force: true);
  }
}

/// Fetches a full HTTP GET response (status, headers, body).
/// On Android while VPN is active (where `addDisallowedApplication` excludes Nori itself
/// from TUN), routes through Xray's local HTTP proxy (`127.0.0.1:httpProxyPort`) first,
/// then automatically falls back to direct `package:http` if the proxy attempt fails.
Future<SmartHttpResponse> smartGetResponseImpl(
  Uri uri, {
  Map<String, String> headers = const {},
  Duration timeout = const Duration(seconds: 12),
  int httpProxyPort = 10809,
}) async {
  final localProxy = NativeStatusBridge.isSupported
      ? await NativeStatusBridge.getLocalProxyInfo()
      : null;
  final vpnOn = localProxy != null
      ? localProxy.running
      : (NativeStatusBridge.isSupported && await NativeStatusBridge.isVpnRunning());
  if (vpnOn) {
    final effPort = (localProxy != null && localProxy.httpPort > 0)
        ? localProxy.httpPort
        : httpProxyPort;
    final proxyTimeout = timeout > const Duration(seconds: 9)
        ? const Duration(seconds: 9)
        : timeout;
    try {
      final proxied = await _viaLocalProxy(
        method: 'GET',
        uri: uri,
        headers: headers,
        timeout: proxyTimeout,
        proxyHost: localProxy?.host ?? '127.0.0.1',
        httpProxyPort: effPort,
        proxyUser: localProxy?.user ?? '',
        proxyPass: localProxy?.pass ?? '',
      );
      if (proxied.statusCode >= 200 && proxied.statusCode < 300) {
        return proxied;
      }
      // If proxy returned a non-2xx error (e.g. geo-blocked RU panel), try direct below.
      try {
        final direct = await http.get(uri, headers: headers).timeout(timeout);
        if (direct.statusCode >= 200 && direct.statusCode < 300) {
          return SmartHttpResponse(
            statusCode: direct.statusCode,
            headers: direct.headers,
            body: utf8.decode(direct.bodyBytes, allowMalformed: true),
          );
        }
      } catch (_) {}
      return proxied;
    } catch (_) {
      // Proxy failed or timed out — fall through to direct connection.
    }
  }

  final res = await http.get(uri, headers: headers).timeout(timeout);
  return SmartHttpResponse(
    statusCode: res.statusCode,
    headers: res.headers,
    body: utf8.decode(res.bodyBytes, allowMalformed: true),
  );
}

/// Sends an HTTP POST request, routing through Xray's local HTTP proxy first on Android
/// when VPN is active (fixes Cloudflare/ISP blocking of crash reporting endpoints),
/// with automatic fallback to direct connection.
Future<SmartHttpResponse> smartPostResponseImpl(
  Uri uri, {
  Map<String, String> headers = const {},
  required String body,
  Duration timeout = const Duration(seconds: 7),
  int httpProxyPort = 10809,
}) async {
  final localProxy = NativeStatusBridge.isSupported
      ? await NativeStatusBridge.getLocalProxyInfo()
      : null;
  final vpnOn = localProxy != null
      ? localProxy.running
      : (NativeStatusBridge.isSupported && await NativeStatusBridge.isVpnRunning());
  if (vpnOn) {
    final effPort = (localProxy != null && localProxy.httpPort > 0)
        ? localProxy.httpPort
        : httpProxyPort;
    final proxyTimeout = timeout > const Duration(seconds: 8)
        ? const Duration(seconds: 8)
        : timeout;
    try {
      final proxied = await _viaLocalProxy(
        method: 'POST',
        uri: uri,
        headers: headers,
        body: body,
        timeout: proxyTimeout,
        proxyHost: localProxy?.host ?? '127.0.0.1',
        httpProxyPort: effPort,
        proxyUser: localProxy?.user ?? '',
        proxyPass: localProxy?.pass ?? '',
      );
      if (proxied.statusCode >= 200 && proxied.statusCode < 300) {
        return proxied;
      }
      try {
        final direct = await http
            .post(uri, headers: headers, body: body)
            .timeout(timeout);
        if (direct.statusCode >= 200 && direct.statusCode < 300) {
          return SmartHttpResponse(
            statusCode: direct.statusCode,
            headers: direct.headers,
            body: utf8.decode(direct.bodyBytes, allowMalformed: true),
          );
        }
      } catch (_) {}
      return proxied;
    } catch (_) {
      // Proxy failed — fall through to direct connection.
    }
  }

  final res = await http.post(uri, headers: headers, body: body).timeout(timeout);
  return SmartHttpResponse(
    statusCode: res.statusCode,
    headers: res.headers,
    body: utf8.decode(res.bodyBytes, allowMalformed: true),
  );
}

/// Fetches text/JSON over HTTPS, routing through local Xray HTTP proxy (127.0.0.1:httpProxyPort)
/// first when Nori's VpnService is active, with automatic fallback to direct connection.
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
  try {
    final res = await smartGetResponseImpl(
      uri,
      headers: {
        'User-Agent': 'Nori/1.0',
        ...headers,
      },
      timeout: timeout,
      httpProxyPort: httpProxyPort,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) return null;
    return res.body;
  } catch (_) {
    return null;
  }
}
