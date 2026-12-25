class MihomoConnection {
  const MihomoConnection({
    required this.id,
    required this.host,
    required this.port,
    required this.network,
    required this.process,
    required this.rule,
    required this.chains,
    required this.upload,
    required this.download,
    required this.start,
  });

  final String id;
  final String host;
  final String port;
  final String network;
  final String process;
  final String rule;
  final List<String> chains;
  final int upload;
  final int download;
  final DateTime start;

  factory MihomoConnection.fromJson(Map<String, dynamic> j) {
    final meta = (j['metadata'] as Map<String, dynamic>?) ?? const {};
    final host = (meta['host']?.toString().trim().isNotEmpty ?? false)
        ? meta['host'].toString()
        : (meta['destinationIP']?.toString() ?? 'unknown');
    final rule = j['rule']?.toString() ?? '';
    final rulePayload = j['rulePayload']?.toString() ?? '';
    return MihomoConnection(
      id: j['id']?.toString() ?? '',
      host: host,
      port: meta['destinationPort']?.toString() ?? '',
      network: (meta['network']?.toString() ?? 'tcp').toUpperCase(),
      process: meta['process']?.toString() ?? '',
      rule: rulePayload.isNotEmpty ? '$rule($rulePayload)' : rule,
      chains: ((j['chains'] as List?) ?? const []).map((e) => e.toString()).toList(),
      upload: (j['upload'] as num?)?.toInt() ?? 0,
      download: (j['download'] as num?)?.toInt() ?? 0,
      start: DateTime.tryParse(j['start']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class MihomoConnectionsSnapshot {
  const MihomoConnectionsSnapshot({
    required this.downloadTotal,
    required this.uploadTotal,
    required this.connections,
  });

  final int downloadTotal;
  final int uploadTotal;
  final List<MihomoConnection> connections;

  static const empty = MihomoConnectionsSnapshot(
    downloadTotal: 0,
    uploadTotal: 0,
    connections: [],
  );
}
