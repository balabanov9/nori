import '../models/floz_models.dart';
import 'mihomo_models.dart';

class MihomoEngineImpl {
  bool get isRunning => false;
  String get coreVersion => '';
  String get workDirPath => '';
  String? get lastError => null;

  Future<String?> start({
    required List<ServerNode> nodes,
    required ServerNode active,
    required RoutingMode mode,
    required FlozSettings settings,
    required int mixedPort,
    required bool enableTun,
    void Function(int downBps, int upBps)? onTraffic,
    void Function(String reason)? onUnexpectedExit,
  }) async =>
      'Mihomo доступен только на Windows Desktop';

  Future<void> stop() async {}
  Future<bool> switchProxy(String proxyName) async => false;
  Future<bool> setMode(RoutingMode mode) async => false;
  Future<String?> reloadConfig({
    required List<ServerNode> nodes,
    required ServerNode active,
    required RoutingMode mode,
    required FlozSettings settings,
    required int mixedPort,
    required bool enableTun,
  }) async =>
      null;

  Future<int?> testProxyDelay(String proxyName, {int timeoutMs = 3500}) async => null;
  Future<MihomoConnectionsSnapshot> fetchConnections() async => MihomoConnectionsSnapshot.empty;
  Future<void> closeAllConnections() async {}
  Future<void> closeConnection(String id) async {}
  Future<void> openConfigFolder() async {}
}
