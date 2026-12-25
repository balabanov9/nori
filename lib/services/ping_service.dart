import 'net_probe_stub.dart' if (dart.library.io) 'net_probe_io.dart';

class PingService {
  static Future<int> tcpPing(
    String host,
    int port, {
    Duration timeout = const Duration(milliseconds: 2200),
  }) {
    return tcpPingImpl(host, port, timeout);
  }
}
