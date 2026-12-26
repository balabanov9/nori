import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import '../models/floz_models.dart';
import 'mihomo_config.dart';
import 'mihomo_models.dart';

/// Manages the Mihomo (Clash Meta) Windows sidecar process, REST API, and live WebSocket traffic.
class MihomoEngineImpl {
  Process? _proc;
  WebSocket? _trafficWs;
  StreamSubscription<dynamic>? _trafficSub;
  int _apiPort = 9097;
  String _secret = '';
  String _coreVersion = '';
  String _workDirPath = '';
  String? _lastError;
  bool _stopping = false;

  bool get isRunning => _proc != null;
  String get coreVersion => _coreVersion;
  String get workDirPath => _workDirPath;
  String? get lastError => _lastError;

  static String _randomSecret() {
    final rng = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return List.generate(24, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  Future<Directory> _ensureWorkDir() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}${Platform.pathSeparator}mihomo');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _workDirPath = dir.path;
    return dir;
  }

  Future<File?> _findBinary() async {
    final sep = Platform.pathSeparator;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      '$exeDir${sep}core${sep}mihomo.exe',
      '$exeDir${sep}mihomo.exe',
      '$exeDir${sep}data${sep}core${sep}mihomo.exe',
    ];
    for (final path in candidates) {
      final f = File(path);
      if (await f.exists()) return f;
    }
    return null;
  }

  Future<(bool hasGeosite, bool hasGeoip)> _syncCoreAssets(
    Directory coreDir,
    Directory workDir,
  ) async {
    final sep = Platform.pathSeparator;
    for (final name in ['geoip.dat', 'geosite.dat', 'country.mmdb', 'wintun.dll']) {
      final src = File('${coreDir.path}$sep$name');
      final dst = File('${workDir.path}$sep$name');
      if (await src.exists()) {
        final copyNeeded = !await dst.exists() ||
            (await src.length()) != (await dst.length());
        if (copyNeeded) {
          try {
            await src.copy(dst.path);
          } catch (_) {}
        }
      }
    }
    final hasGeosite = await File('${workDir.path}${sep}geosite.dat').exists();
    final hasGeoip = await File('${workDir.path}${sep}geoip.dat').exists();
    return (hasGeosite, hasGeoip);
  }

  Future<int> _pickFreeApiPort() async {
    try {
      final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final p = srv.port;
      await srv.close();
      return p;
    } catch (_) {
      return 9097;
    }
  }

  Future<String?> start({
    required List<ServerNode> nodes,
    required ServerNode active,
    required RoutingMode mode,
    required FlozSettings settings,
    required int mixedPort,
    required bool enableTun,
    void Function(int downBps, int upBps)? onTraffic,
    void Function(String reason)? onUnexpectedExit,
  }) async {
    await stop();
    _lastError = null;
    _stopping = false;

    final bin = await _findBinary();
    if (bin == null) {
      _lastError = 'Файл ядра core/mihomo.exe не найден рядом с Nori.exe';
      return _lastError;
    }

    // A working REST API alone does not mean the proxy port was available.
    try {
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, mixedPort);
      await probe.close();
    } on SocketException {
      _lastError = 'Порт 127.0.0.1:$mixedPort занят или недоступен';
      return _lastError;
    }

    final workDir = await _ensureWorkDir();
    final (hasGeosite, hasGeoip) = await _syncCoreAssets(bin.parent, workDir);
    _apiPort = await _pickFreeApiPort();
    _secret = _randomSecret();

    final yaml = MihomoConfigBuilder.buildYaml(
      nodes: nodes,
      active: active,
      mode: mode,
      settings: settings,
      mixedPort: mixedPort,
      apiPort: _apiPort,
      apiSecret: _secret,
      enableTun: enableTun,
      hasGeosite: hasGeosite,
      hasGeoip: hasGeoip,
    );

    final cfgFile = File('${workDir.path}${Platform.pathSeparator}config.yaml');
    await cfgFile.writeAsString(yaml, flush: true);

    final stderrBuf = StringBuffer();
    try {
      final proc = await Process.start(
        bin.path,
        ['-d', workDir.path, '-f', cfgFile.path],
        workingDirectory: workDir.path,
        runInShell: false,
      );
      _proc = proc;
      proc.stdout.transform(utf8.decoder).listen((_) {});
      proc.stderr.transform(utf8.decoder).listen((chunk) {
        if (stderrBuf.length < 2000) stderrBuf.write(chunk);
      });
      unawaited(proc.exitCode.then((code) {
        if (!_stopping && _proc == proc) {
          _proc = null;
          _closeTrafficSocket();
          final msg = stderrBuf.toString().trim();
          _lastError = msg.isNotEmpty
              ? 'Mihomo завершился ($code): ${msg.split('\n').last}'
              : 'Ядро Mihomo неожиданно остановилось (код $code)';
          onUnexpectedExit?.call(_lastError!);
        }
      }));
    } catch (e) {
      _lastError = 'Не удалось запустить Mihomo: $e';
      return _lastError;
    }

    final ready = await _waitForApi();
    if (!ready) {
      final err = stderrBuf.toString().trim();
      await stop();
      _lastError = err.isNotEmpty
          ? 'Mihomo не запустился: ${err.split('\n').last}'
          : 'Mihomo не ответил на локальном API';
      return _lastError;
    }

    if (onTraffic != null) {
      _connectTrafficSocket(onTraffic);
    }
    return null;
  }

  Future<bool> _waitForApi() async {
    final deadline = DateTime.now().add(const Duration(seconds: 7));
    while (DateTime.now().isBefore(deadline)) {
      if (_proc == null) return false;
      final res = await _apiRequest('GET', '/version', timeout: const Duration(milliseconds: 500));
      if (res != null && res.$1 == 200) {
        try {
          final m = jsonDecode(res.$2) as Map<String, dynamic>;
          _coreVersion = (m['version']?.toString() ?? 'Mihomo').trim();
        } catch (_) {
          _coreVersion = 'Mihomo';
        }
        return true;
      }
      await Future<void>.delayed(const Duration(milliseconds: 140));
    }
    return false;
  }

  void _connectTrafficSocket(void Function(int downBps, int upBps) onTraffic) {
    _closeTrafficSocket();
    final url = 'ws://127.0.0.1:$_apiPort/traffic?token=${Uri.encodeQueryComponent(_secret)}';
    final owner = _proc;
    WebSocket.connect(url).then((ws) {
      if (_stopping || _proc == null || _proc != owner) {
        ws.close();
        return;
      }
      _trafficWs = ws;
      _trafficSub = ws.listen(
        (event) {
          try {
            final map = jsonDecode(event.toString()) as Map<String, dynamic>;
            final down = (map['down'] as num?)?.toInt() ?? 0;
            final up = (map['up'] as num?)?.toInt() ?? 0;
            onTraffic(down, up);
          } catch (_) {}
        },
        onError: (_) {},
        onDone: () {},
      );
    }).catchError((_) {});
  }

  void _closeTrafficSocket() {
    _trafficSub?.cancel();
    _trafficSub = null;
    try {
      _trafficWs?.close();
    } catch (_) {}
    _trafficWs = null;
  }

  Future<void> stop() async {
    _stopping = true;
    _closeTrafficSocket();
    final proc = _proc;
    _proc = null;
    if (proc != null) {
      try {
        proc.kill(ProcessSignal.sigterm);
        await proc.exitCode.timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            proc.kill(ProcessSignal.sigkill);
            return -1;
          },
        );
      } catch (_) {}
    }
  }

  Future<(int, String)?> _apiRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..findProxy = (_) => 'DIRECT';
    try {
      final uri = Uri.parse('http://127.0.0.1:$_apiPort$path');
      final req = await client.openUrl(method, uri).timeout(timeout);
      req.headers.set('Authorization', 'Bearer $_secret');
      if (body != null) {
        final bytes = utf8.encode(jsonEncode(body));
        req.headers.set('Content-Type', 'application/json; charset=utf-8');
        req.headers.set(HttpHeaders.contentLengthHeader, bytes.length.toString());
        req.add(bytes);
      }
      final res = await req.close().timeout(timeout);
      final text = await utf8.decoder.bind(res).join().timeout(timeout);
      return (res.statusCode, text);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> switchProxy(String proxyName) async {
    if (!isRunning) return false;
    final res = await _apiRequest(
      'PUT',
      '/proxies/PROXY',
      body: {'name': proxyName},
    );
    return res != null && res.$1 >= 200 && res.$1 < 300;
  }

  Future<bool> setMode(RoutingMode mode) async {
    if (!isRunning) return false;
    final res = await _apiRequest(
      'PATCH',
      '/configs',
      body: {'mode': MihomoConfigBuilder.mihomoMode(mode)},
    );
    return res != null && res.$1 >= 200 && res.$1 < 300;
  }

  Future<String?> reloadConfig({
    required List<ServerNode> nodes,
    required ServerNode active,
    required RoutingMode mode,
    required FlozSettings settings,
    required int mixedPort,
    required bool enableTun,
  }) async {
    if (!isRunning) return 'Ядро Mihomo остановлено';
    final workDir = await _ensureWorkDir();
    final sep = Platform.pathSeparator;
    final hasGeosite = await File('${workDir.path}${sep}geosite.dat').exists();
    final hasGeoip = await File('${workDir.path}${sep}geoip.dat').exists();
    final yaml = MihomoConfigBuilder.buildYaml(
      nodes: nodes,
      active: active,
      mode: mode,
      settings: settings,
      mixedPort: mixedPort,
      apiPort: _apiPort,
      apiSecret: _secret,
      enableTun: enableTun,
      hasGeosite: hasGeosite,
      hasGeoip: hasGeoip,
    );
    final cfgFile = File('${workDir.path}${sep}config.yaml');
    await cfgFile.writeAsString(yaml, flush: true);
    final res = await _apiRequest(
      'PUT',
      '/configs?force=true',
      body: {'path': cfgFile.path},
      timeout: const Duration(seconds: 6),
    );
    if (res == null || res.$1 >= 300) {
      return 'Не удалось применить конфиг Mihomo';
    }
    return null;
  }

  Future<int?> testProxyDelay(String proxyName, {int timeoutMs = 3500}) async {
    if (!isRunning) return null;
    final encoded = Uri.encodeComponent(proxyName);
    final url = Uri.encodeQueryComponent('https://www.gstatic.com/generate_204');
    final res = await _apiRequest(
      'GET',
      '/proxies/$encoded/delay?url=$url&timeout=$timeoutMs',
      timeout: Duration(milliseconds: timeoutMs + 1500),
    );
    if (res == null || res.$1 != 200) return -1;
    try {
      final m = jsonDecode(res.$2) as Map<String, dynamic>;
      final d = (m['delay'] as num?)?.toInt();
      return (d != null && d > 0) ? d : -1;
    } catch (_) {
      return -1;
    }
  }

  Future<MihomoConnectionsSnapshot> fetchConnections() async {
    if (!isRunning) return MihomoConnectionsSnapshot.empty;
    final res = await _apiRequest('GET', '/connections', timeout: const Duration(seconds: 2));
    if (res == null || res.$1 != 200) return MihomoConnectionsSnapshot.empty;
    try {
      final m = jsonDecode(res.$2) as Map<String, dynamic>;
      final list = ((m['connections'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MihomoConnection.fromJson)
          .toList();
      return MihomoConnectionsSnapshot(
        downloadTotal: (m['downloadTotal'] as num?)?.toInt() ?? 0,
        uploadTotal: (m['uploadTotal'] as num?)?.toInt() ?? 0,
        connections: list,
      );
    } catch (_) {
      return MihomoConnectionsSnapshot.empty;
    }
  }

  Future<void> closeAllConnections() async {
    if (!isRunning) return;
    await _apiRequest('DELETE', '/connections');
  }

  Future<void> closeConnection(String id) async {
    if (!isRunning) return;
    await _apiRequest('DELETE', '/connections/${Uri.encodeComponent(id)}');
  }

  Future<void> openConfigFolder() async {
    if (!Platform.isWindows) return;
    final dir = await _ensureWorkDir();
    try {
      await Process.start('explorer.exe', [dir.path], runInShell: false);
    } catch (_) {}
  }
}
