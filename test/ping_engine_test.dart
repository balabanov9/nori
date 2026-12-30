import 'dart:async';
import 'dart:io';

import 'package:flozvpn_app/models/floz_models.dart';
import 'package:flozvpn_app/services/ping_service.dart';
import 'package:flozvpn_app/state/floz_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('org.flozvpn/native_status');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('tcpPingBatch streams live results against local TCP sockets and respects cancel', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((s) => s.destroy());

    final streamed = <String, int>{};
    final res = await PingService.tcpPingBatch(
      [
        (id: 'ok1', host: '127.0.0.1', port: server.port),
        (id: 'ok2', host: 'localhost', port: server.port),
        (id: 'bad', host: '', port: 443),
      ],
      timeout: const Duration(milliseconds: 1000),
      concurrency: 2,
      onResult: (id, ms) => streamed[id] = ms,
    );

    expect(res['ok1'], greaterThan(0));
    expect(res['ok2'], greaterThan(0));
    expect(res['bad'], -1);
    expect(streamed, equals(res));

    var cancelled = false;
    final partial = <String, int>{};
    await PingService.tcpPingBatch(
      [
        (id: 'a', host: '127.0.0.1', port: server.port),
        (id: 'b', host: '127.0.0.1', port: server.port),
        (id: 'c', host: '127.0.0.1', port: server.port),
      ],
      concurrency: 1,
      isCancelled: () => cancelled,
      onResult: (id, ms) {
        partial[id] = ms;
        cancelled = true;
      },
    );
    expect(partial.length, 1);
  });

  test('Android urlTestNodes streams progress live and supports cancelPingAll', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final completer = Completer<Map<String, int>>();
    var cancelCalled = false;
    int? capturedRunId;

    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'urlTestNodes') {
        final args = call.arguments as Map;
        capturedRunId = args['runId'] as int;
        return completer.future;
      }
      if (call.method == 'cancelUrlTest') {
        cancelCalled = true;
        return true;
      }
      return null;
    });

    final ctrl = FlozController(seedDemo: false);
    addTearDown(ctrl.dispose);
    ctrl.settings.haptics = false;
    ctrl.servers = [
      ServerNode(
        id: 'n1',
        name: 'Финляндия',
        protocol: ProxyProtocol.vless,
        host: 'fi.example',
        port: 443,
        rawUri: 'vless://u@fi.example:443#FI',
        group: 'Вручную',
      ),
      ServerNode(
        id: 'n2',
        name: 'Нидерланды',
        protocol: ProxyProtocol.vless,
        host: 'nl.example',
        port: 443,
        rawUri: 'vless://u@nl.example:443#NL',
        group: 'Вручную',
      ),
    ];
    ctrl.activeServerId = 'n1';

    final pingFuture = ctrl.pingAll();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(ctrl.isPingingAll, isTrue);
    expect(ctrl.pingTotal, 2);
    expect(ctrl.isPingingNode('n1'), isTrue);
    expect(capturedRunId, isNotNull);

    // Simulate live streaming progress from MainActivity.kt for n1 before n2 finishes!
    final codec = const StandardMethodCodec();
    await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(
        MethodCall('onUrlTestProgress', {
          'runId': capturedRunId,
          'id': 'n1',
          'pingMs': 38,
        }),
      ),
      (_) {},
    );

    expect(ctrl.servers[0].pingMs, 38);
    expect(ctrl.isPingingNode('n1'), isFalse);
    expect(ctrl.isPingingNode('n2'), isTrue);
    expect(ctrl.pingCompleted, 1);

    // Cancel mid-flight -> kills native test cleanly, keeps already-streamed 38 ms!
    ctrl.cancelPingAll();
    expect(ctrl.isPingingAll, isFalse);
    expect(cancelCalled, isTrue);
    expect(ctrl.servers[0].pingMs, 38);

    completer.complete({'n1': 38, 'n2': 99});
    await pingFuture;
    expect(ctrl.servers[1].pingMs, isNull);
  });

  test('pingOne tracks independent per-node spinner state', () async {
    final ctrl = FlozController(seedDemo: true);
    addTearDown(ctrl.dispose);
    final node = ctrl.servers.first;
    final fut = ctrl.pingOne(node);
    expect(ctrl.isPingingNode(node.id), isTrue);
    await fut;
    expect(ctrl.isPingingNode(node.id), isFalse);
    expect(node.pingMs, greaterThan(0));
  });

  test('forwards fragmentMode and timeoutMs to native urlTestNodes', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    Map<dynamic, dynamic>? capturedArgs;

    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'urlTestNodes') {
        capturedArgs = call.arguments as Map;
        return {'n1': 64};
      }
      return null;
    });

    final ctrl = FlozController(seedDemo: false);
    addTearDown(ctrl.dispose);
    ctrl.settings.haptics = false;
    ctrl.settings.fragmentMode = 'strong';
    ctrl.servers = [
      ServerNode(
        id: 'n1',
        name: 'Германия',
        protocol: ProxyProtocol.vless,
        host: 'de.example.com',
        port: 443,
        rawUri: 'vless://11111111-1111-1111-1111-111111111111@de.example.com:443?security=reality&sni=example.com&pbk=abc#DE',
        group: 'Вручную',
      ),
    ];
    ctrl.activeServerId = 'n1';

    await ctrl.pingOne(ctrl.servers.first, save: false);
    expect(capturedArgs, isNotNull);
    expect(capturedArgs!['fragmentMode'], 'strong');
    expect(capturedArgs!['timeoutMs'], 4500);
    expect(ctrl.servers.first.pingMs, 64);
  });
}
