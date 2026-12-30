import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/floz_models.dart';
import 'native_status_bridge.dart';

/// Pre-resolves [host] BEFORE starting the RTT stopwatch so DNS lookup latency
/// never pollutes server ping. Uses an optional per-batch [dnsCache] to avoid
/// redundant lookups when multiple nodes share the same domain.
Future<int> tcpPingImpl(
  String host,
  int port,
  Duration timeout, {
  Map<String, Future<InternetAddress?>>? dnsCache,
}) async {
  if (host.isEmpty || port <= 0 || port > 65535) return -1;

  InternetAddress? addr = InternetAddress.tryParse(host);
  if (addr == null) {
    final lookupFuture = dnsCache != null
        ? dnsCache.putIfAbsent(host, () => _resolveHost(host, timeout))
        : _resolveHost(host, timeout);
    addr = await lookupFuture;
    if (addr == null) return -1;
  }

  final first = await _connectOnce(addr, port, timeout);
  if (first <= 0) return -1;
  // Eliminate single-packet jitter spikes with one fast confirmation probe when slow.
  if (first > 200 && timeout.inMilliseconds >= 1200) {
    final second = await _connectOnce(
      addr,
      port,
      Duration(milliseconds: (timeout.inMilliseconds * 0.65).round().clamp(600, 1800)),
    );
    if (second > 0 && second < first) return second;
  }
  return first;
}

Future<InternetAddress?> _resolveHost(String host, Duration timeout) async {
  try {
    final addrs = await InternetAddress.lookup(host).timeout(timeout);
    if (addrs.isEmpty) return null;
    for (final a in addrs) {
      if (a.type == InternetAddressType.IPv4) return a;
    }
    return addrs.first;
  } catch (_) {
    return null;
  }
}

Future<int> _connectOnce(
  InternetAddress addr,
  int port,
  Duration timeout,
) async {
  final sw = Stopwatch()..start();
  Socket? sock;
  try {
    sock = await Socket.connect(addr, port, timeout: timeout);
    sw.stop();
    return sw.elapsedMilliseconds.clamp(1, 9999);
  } catch (_) {
    return -1;
  } finally {
    sock?.destroy();
  }
}

/// Runs bounded-concurrency TCP pings with shared DNS pre-resolution and live
/// per-node progress callbacks (prevents socket flooding on 50+ node lists).
Future<Map<String, int>> tcpPingBatchImpl(
  List<({String id, String host, int port})> targets, {
  Duration timeout = const Duration(milliseconds: 2200),
  int concurrency = 12,
  bool Function()? isCancelled,
  void Function(String id, int pingMs)? onResult,
}) async {
  final results = <String, int>{};
  if (targets.isEmpty) return results;

  final dnsCache = <String, Future<InternetAddress?>>{};
  var cursor = 0;
  final workers = targets.length < concurrency ? targets.length : concurrency;

  Future<void> worker() async {
    while (cursor < targets.length) {
      if (isCancelled?.call() == true) return;
      final item = targets[cursor++];
      final ms = await tcpPingImpl(
        item.host,
        item.port,
        timeout,
        dnsCache: dnsCache,
      );
      if (isCancelled?.call() == true) return;
      results[item.id] = ms;
      onResult?.call(item.id, ms);
    }
  }

  await Future.wait(List.generate(workers, (_) => worker()));
  return results;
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
      final lp = NativeStatusBridge.isSupported
          ? await NativeStatusBridge.getLocalProxyInfo()
          : null;
      final effHost = (lp != null && lp.running && lp.host.isNotEmpty)
          ? lp.host
          : '127.0.0.1';
      final effPort = (lp != null && lp.running && lp.httpPort > 0)
          ? lp.httpPort
          : httpProxyPort;
      client.findProxy = (_) => 'PROXY $effHost:$effPort';
      if (lp != null && lp.hasAuth) {
        final c = client;
        c.addProxyCredentials(effHost, effPort, '', HttpClientBasicCredentials(lp.user, lp.pass));
        c.authenticateProxy = (host, port, scheme, realm) async {
          c.addProxyCredentials(host, port, realm ?? '', HttpClientBasicCredentials(lp.user, lp.pass));
          return true;
        };
      }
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
      final lp = NativeStatusBridge.isSupported
          ? await NativeStatusBridge.getLocalProxyInfo()
          : null;
      final effHost = (lp != null && lp.running && lp.host.isNotEmpty)
          ? lp.host
          : '127.0.0.1';
      final effPort = (lp != null && lp.running && lp.httpPort > 0)
          ? lp.httpPort
          : httpProxyPort;
      client.findProxy = (_) => 'PROXY $effHost:$effPort';
      if (lp != null && lp.hasAuth) {
        final c = client;
        c.addProxyCredentials(effHost, effPort, '', HttpClientBasicCredentials(lp.user, lp.pass));
        c.authenticateProxy = (host, port, scheme, realm) async {
          c.addProxyCredentials(host, port, realm ?? '', HttpClientBasicCredentials(lp.user, lp.pass));
          return true;
        };
      }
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
