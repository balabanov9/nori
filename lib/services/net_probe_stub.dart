import '../models/floz_models.dart';

Future<int> tcpPingImpl(String host, int port, Duration timeout) async => -1;

Future<Map<String, int>> tcpPingBatchImpl(
  List<({String id, String host, int port})> targets, {
  Duration timeout = const Duration(milliseconds: 2200),
  int concurrency = 12,
  bool Function()? isCancelled,
  void Function(String id, int pingMs)? onResult,
}) async {
  final out = <String, int>{};
  for (final t in targets) {
    if (isCancelled?.call() == true) break;
    out[t.id] = -1;
    onResult?.call(t.id, -1);
  }
  return out;
}

Future<bool> isLocalPortOpenImpl(int port) async => false;

Future<ServiceCheckResult> checkServiceImpl(
  ServiceTarget target, {
  int? httpProxyPort,
  Duration timeout = const Duration(seconds: 5),
}) async {
  return ServiceCheckResult(
    target: target,
    state: ProbeState.idle,
    detail: 'В браузере недоступно (CORS) — проверьте в APK/Linux',
    viaProxy: false,
  );
}

Future<String?> fetchExitIpImpl({int? httpProxyPort}) async => null;
