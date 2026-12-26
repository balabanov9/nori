import 'dart:async';
import 'dart:io';

import 'package:flozvpn_app/models/floz_models.dart';
import 'package:flozvpn_app/services/mihomo_config.dart';
import 'package:flozvpn_app/services/mihomo_engine.dart';
import 'package:flozvpn_app/services/windows_system_proxy_io.dart';
import 'package:flozvpn_app/state/floz_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:win32_registry/win32_registry.dart';
import 'package:yaml/yaml.dart';

class FakeCore extends MihomoEngine {
  bool running = false;
  int starts = 0;
  final groups = <List<String>>[];
  @override
  bool get isRunning => running;
  @override
  Future<String?> start({
    required List<ServerNode> nodes,
    required ServerNode active,
    required RoutingMode mode,
    required FlozSettings settings,
    required int mixedPort,
    required bool enableTun,
    void Function(int, int)? onTraffic,
    void Function(String)? onUnexpectedExit,
  }) async {
    starts++;
    running = true;
    groups.add(nodes.map((n) => n.group).toList());
    return null;
  }

  @override
  Future<void> stop() async {
    running = false;
  }

  @override
  Future<bool> switchProxy(String proxyName) async => false;
  @override
  Future<String?> reloadConfig({
    required List<ServerNode> nodes,
    required ServerNode active,
    required RoutingMode mode,
    required FlozSettings settings,
    required int mixedPort,
    required bool enableTun,
  }) async {
    groups.add(nodes.map((n) => n.group).toList());
    return null;
  }
}

class DesktopController extends FlozController {
  DesktopController(FakeCore core, Future<bool> Function(int) enable)
    : super(
        seedDemo: false,
        desktopEngine: core,
        enableProxy: enable,
        restoreProxy: () async => true,
      );
  @override
  bool get isDesktopWindows => true;
  @override
  bool get isWindowsAdmin => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProxySession session;
  late Map<String, RegistryValue> registry;
  bool proxy(int? port, {String? fail}) => session.apply(
    port: port,
    read: (k) => registry[k],
    write: (k, v) {
      if (k == fail) throw StateError('denied');
      if (v == null) {
        registry.remove(k);
      } else {
        registry[k] = v;
      }
    },
  );
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    session = ProxySession();
    registry = {
      'ProxyServer': const RegistryValue.string('corp:8000'),
      'ProxyEnable': const RegistryValue.dword(1),
    };
  });
  test('no-op exit and two port changes preserve original Windows proxy', () {
    final original = Map.of(registry);
    expect(proxy(null), isTrue);
    expect(registry, original);
    expect(proxy(10809), isTrue);
    expect(proxy(10810), isTrue);
    expect(proxy(null), isTrue);
    expect(registry, original);
  });
  test('a partial proxy write rolls back and external changes win', () {
    final original = Map.of(registry);
    expect(proxy(10809, fail: 'ProxyOverride'), isFalse);
    expect(registry, original);
    proxy(10809);
    registry['ProxyServer'] = const RegistryValue.string('other:1234');
    final other = Map.of(registry);
    proxy(null);
    expect(registry, other);
  });
  test('edited bypass survives a port change and disconnect', () {
    proxy(10809);
    registry['ProxyOverride'] = const RegistryValue.string('corp.local');
    proxy(10810);
    expect(registry['ProxyOverride'], const RegistryValue.string('corp.local'));
    proxy(null);
    expect(registry['ProxyServer'], const RegistryValue.string('corp:8000'));
    expect(registry['ProxyOverride'], const RegistryValue.string('corp.local'));
  });
  late FakeCore core;
  DesktopController make(Future<bool> Function(int) enable) {
    core = FakeCore();
    final c = DesktopController(core, enable);
    c.settings.haptics = false;
    c.settings.autoCheckOnConnect = false;
    c.settings.autoPickFastest = false;
    for (final g in ['A', 'B']) {
      c.subscriptions.add(
        SubscriptionInfo(
          id: g,
          name: g,
          url: 'https://$g.invalid',
          updatedAt: DateTime.now(),
          count: 1,
        ),
      );
      c.servers.add(
        ServerNode(
          id: g,
          name: g,
          group: g,
          protocol: ProxyProtocol.vless,
          host: '$g.invalid',
          port: 443,
          rawUri: '',
        ),
      );
    }
    c.activeServerId = 'A';
    return c;
  }

  testWidgets('disconnect during proxy setup cannot revive the session', (
    tester,
  ) async {
    final proxyDone = Completer<bool>();
    final c = make((_) => proxyDone.future);
    c.toggleConnect();
    await tester.pump();
    expect(core.isRunning, isTrue);
    c.toggleConnect();
    proxyDone.complete(true);
    await tester.pump();
    expect(c.status, TunnelStatus.disconnected);
    expect(core.isRunning, isFalse);
    c.dispose();
  });
  testWidgets('a stale start failure cannot cancel a new connection', (
    tester,
  ) async {
    final pending = Completer<bool>();
    var calls = 0;
    final c = make((_) => calls++ == 0 ? pending.future : Future.value(true));
    c.toggleConnect();
    await tester.pump();
    c.toggleConnect();
    c.toggleConnect();
    pending.completeError(StateError('cancelled'));
    await tester.pump();
    expect(core.starts, 2);
    expect(c.status, TunnelStatus.connected);
    expect(c.lastVpnError, isNull);
    await c.shutdownDesktopCleanly();
    c.dispose();
  });
  testWidgets('a failed proxy write stops the core and reports the error', (
    tester,
  ) async {
    final c = make((_) async => false);
    c.toggleConnect();
    await tester.pump();
    expect(c.status, TunnelStatus.disconnected);
    expect(c.lastVpnError, contains('прокси'));
    expect(core.isRunning, isFalse);
    c.dispose();
  });
  testWidgets(
    'profile preview leaves the live group alone and selecting reloads missing nodes',
    (tester) async {
      final c = make((_) async => true);
      c.toggleConnect();
      await tester.pump();
      c.selectSubscription('B');
      c.setRoutingMode(RoutingMode.global);
      await tester.pump(const Duration(milliseconds: 400));
      expect(core.groups.last, ['A']);
      c.selectServer('B');
      await tester.pump(const Duration(milliseconds: 400));
      expect(core.groups.last, ['B']);
      await c.restartDesktopCore();
      expect(core.starts, 2);
      await c.shutdownDesktopCleanly();
      expect(core.isRunning, isFalse);
      c.dispose();
    },
  );
  final binary = Platform.environment['NORI_TEST_MIHOMO'];
  if (binary != null) {
    test(
      'Mihomo validates configurations for all modes and protocols',
      () async {
        final tmp = await Directory.systemTemp.createTemp('nori-core-test-');
        addTearDown(() => tmp.delete(recursive: true));
        final nodes = [
          for (final proto in ProxyProtocol.values)
            ServerNode(
              id: proto.name,
              name: proto.label,
              protocol: proto,
              host: 'server.invalid',
              port: 443,
              rawUri: '',
              security: 'tls',
              uuidOrPass: '11111111-2222-4333-8444-555555555555',
            ),
        ];
        for (final mode in RoutingMode.values) {
          for (final tun in [true, false]) {
            final config = MihomoConfigBuilder.buildYaml(
              nodes: nodes,
              active: nodes.first,
              mode: mode,
              settings: FlozSettings(),
              mixedPort: 10809,
              apiPort: 9097,
              apiSecret: 'test',
              enableTun: tun,
              hasGeoip: false,
              hasGeosite: false,
            );
            final file = await File('${tmp.path}/test.yaml')
                .writeAsString(config);
            final result = await Process.run(binary, [
              '-t',
              '-d',
              tmp.path,
              '-f',
              file.path,
            ]);
            expect(
              result.exitCode,
              0,
              reason: '$mode tun=$tun ${result.stdout} ${result.stderr}',
            );
          }
        }
      },
    );
  }
  test('global routing always uses the selected PROXY group', () {
    final c = make((_) async => true);
    final y = loadYaml(
      MihomoConfigBuilder.buildYaml(
        nodes: c.servers,
        active: c.servers.first,
        mode: RoutingMode.global,
        settings: c.settings,
        mixedPort: 10809,
        apiPort: 9097,
        apiSecret: 'test',
        enableTun: false,
      ),
    );
    expect(y['mode'], 'rule');
    expect(y['rules'], ['MATCH,PROXY']);
    expect(y['dns']['proxy-server-nameserver'], isNotEmpty);
    c.dispose();
  });
}
