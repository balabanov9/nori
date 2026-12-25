import '../models/floz_models.dart';

Future<int> tcpPingImpl(String host, int port, Duration timeout) async => -1;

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
