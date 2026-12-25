import 'package:flutter/foundation.dart';

import 'net_probe_stub.dart' if (dart.library.io) 'net_probe_io.dart';

/// Lightweight local Xray-core runtime probe.
/// Never fakes core status: reports true only if the local HTTP/SOCKS port accepts TCP.
class XrayCoreClient {
  const XrayCoreClient({
    required this.socksPort,
    required this.httpPort,
    required this.apiPort,
  });

  final int socksPort;
  final int httpPort;
  final int apiPort;

  Future<XrayProbeStatus> probe() async {
    if (kIsWeb) {
      return const XrayProbeStatus(
        socksUp: false,
        httpUp: false,
        apiUp: false,
        label: 'Web-превью (ядро Xray работает на Android / Linux)',
      );
    }
    final results = await Future.wait([
      isLocalPortOpenImpl(socksPort),
      isLocalPortOpenImpl(httpPort),
      isLocalPortOpenImpl(apiPort),
    ]);
    final socks = results[0];
    final http = results[1];
    final api = results[2];
    if (socks && http) {
      return XrayProbeStatus(
        socksUp: true,
        httpUp: true,
        apiUp: api,
        label: 'Xray активен · SOCKS :$socksPort / HTTP :$httpPort',
      );
    }
    if (socks || http) {
      return XrayProbeStatus(
        socksUp: socks,
        httpUp: http,
        apiUp: api,
        label: 'Частично запущен · проверьте порты $socksPort/$httpPort',
      );
    }
    return XrayProbeStatus(
      socksUp: false,
      httpUp: false,
      apiUp: false,
      label: 'Демон Xray не запущен на 127.0.0.1:$socksPort',
    );
  }
}

class XrayProbeStatus {
  const XrayProbeStatus({
    required this.socksUp,
    required this.httpUp,
    required this.apiUp,
    required this.label,
    this.packetTunnel = false,
  });

  final bool socksUp;
  final bool httpUp;
  final bool apiUp;
  final String label;

  final bool packetTunnel;
  bool get isReady => packetTunnel || (socksUp && httpUp);
}
