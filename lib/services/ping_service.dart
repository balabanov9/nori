import 'net_probe_stub.dart' if (dart.library.io) 'net_probe_io.dart';

class PingService {
  static Future<int> tcpPing(
    String host,
    int port, {
    Duration timeout = const Duration(milliseconds: 2200),
  }) {
    return tcpPingImpl(host, port, timeout);
  }

  /// Bounded-concurrency TCP ping batch with shared DNS pre-resolution and
  /// live per-node callbacks.
  static Future<Map<String, int>> tcpPingBatch(
    List<({String id, String host, int port})> targets, {
    Duration timeout = const Duration(milliseconds: 2200),
    int concurrency = 12,
    bool Function()? isCancelled,
    void Function(String id, int pingMs)? onResult,
  }) {
    return tcpPingBatchImpl(
      targets,
      timeout: timeout,
      concurrency: concurrency,
      isCancelled: isCancelled,
      onResult: onResult,
    );
  }
}
