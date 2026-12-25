import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/floz_models.dart';

Future<int> tcpPingImpl(String host, int port, Duration timeout) async {
  if (host.isEmpty || port <= 0 || port > 65535) return -1;
  final sw = Stopwatch()..start();
  Socket? sock;
  try {
    sock = await Socket.connect(host, port, timeout: timeout);
    sw.stop();
    return sw.elapsedMilliseconds.clamp(1, 9999);
  } catch (_) {
    return -1;
  } finally {
    sock?.destroy();
  }
}

Future<bool> isLocalPortOpenImpl(int port) async {
  Socket? sock;
  try {
    sock = await Socket.connect(
      InternetAddress.loopbackIPv4,
      port,
      timeout: const Duration(milliseconds: 350),
    );
    return true;
  } catch (_) {
    return false;
  } finally {
    sock?.destroy();
  }
}

Future<ServiceCheckResult> checkServiceImpl(
  ServiceTarget target, {
  int? httpProxyPort,
  Duration timeout = const Duration(seconds: 5),
}) async {
  final viaProxy = httpProxyPort != null;
  final route = viaProxy ? ' (Xray)' : Platform.isIOS ? '' : ' (напрямую)';
  final sw = Stopwatch()..start();
  HttpClient? client;
  try {
    client = HttpClient()..connectionTimeout = timeout;
    if (viaProxy) {
      client.findProxy = (_) => 'PROXY 127.0.0.1:$httpProxyPort';
    }
    final req = await client.getUrl(Uri.parse(target.url)).timeout(timeout);
    req.followRedirects = false;
    req.headers.set(
      HttpHeaders.userAgentHeader,
      'Mozilla/5.0 (compatible; Nori-Check/1.0)',
    );
    final res = await req.close().timeout(timeout);
    await res.drain<void>().timeout(timeout);
    sw.stop();

    final ms = sw.elapsedMilliseconds;
    final code = res.statusCode;

    if (code == 451 || code == 403) {
      return ServiceCheckResult(
        target: target,
        state: ProbeState.blocked,
        latencyMs: ms,
        statusCode: code,
        detail: 'HTTP $code · регион/доступ ограничен',
        viaProxy: viaProxy,
      );
    }
    if ((code >= 200 && code < 400) || code == 404 || code == 405) {
      final slow = ms >= 900;
      return ServiceCheckResult(
        target: target,
        state: slow ? ProbeState.slow : ProbeState.ok,
        latencyMs: ms,
        statusCode: code,
        detail: slow
            ? '$code · медленно$route'
            : '$code · работает$route',
        viaProxy: viaProxy,
      );
    }
    return ServiceCheckResult(
      target: target,
      state: ProbeState.slow,
      latencyMs: ms,
      statusCode: code,
      detail: 'HTTP $code',
      viaProxy: viaProxy,
    );
  } on TimeoutException {
    sw.stop();
    return ServiceCheckResult(
      target: target,
      state: ProbeState.blocked,
      latencyMs: -1,
      detail: 'Таймаут · похоже заблокировано',
      viaProxy: viaProxy,
    );
  } on HandshakeException {
    sw.stop();
    return ServiceCheckResult(
      target: target,
      state: ProbeState.blocked,
      latencyMs: -1,
      detail: 'Сброс TLS / DPI',
      viaProxy: viaProxy,
    );
  } catch (_) {
    sw.stop();
    return ServiceCheckResult(
      target: target,
      state: ProbeState.blocked,
      latencyMs: -1,
      detail: 'Нет ответа',
      viaProxy: viaProxy,
    );
  } finally {
    client?.close(force: true);
  }
}

Future<String?> fetchExitIpImpl({int? httpProxyPort}) async {
  HttpClient? client;
  try {
    client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    if (httpProxyPort != null) {
      client.findProxy = (_) => 'PROXY 127.0.0.1:$httpProxyPort';
    }
    final req = await client
        .getUrl(Uri.parse('https://api.ipify.org?format=json'))
        .timeout(const Duration(seconds: 4));
    final res = await req.close().timeout(const Duration(seconds: 4));
    if (res.statusCode != 200) return null;
    final body = await utf8.decoder.bind(res).join();
    final map = jsonDecode(body) as Map<String, dynamic>;
    return map['ip']?.toString();
  } catch (_) {
    return null;
  } finally {
    client?.close(force: true);
  }
}
