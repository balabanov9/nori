import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flozvpn_app/services/xray_config.dart';
import 'package:flozvpn_app/main.dart';
import 'package:flozvpn_app/models/floz_models.dart';
import 'package:flozvpn_app/state/floz_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const channel = MethodChannel('org.flozvpn/native_status');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  testWidgets('iOS cannot report a VPN session without a tunnel', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'startVpn') return 'error:Разрешение отклонено';
      return null;
    });
    final controller = FlozController(seedDemo: false);
    try {
      controller.settings.haptics = false;
      controller.servers = [
        ServerNode(
          id: 'test',
          name: 'Test',
          protocol: ProxyProtocol.vless,
          host: 'test.invalid',
          port: 443,
          rawUri: 'vless://test.invalid',
        ),
      ];
      controller.activeServerId = 'test';
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        FlozVpnApp(controller: controller, animateAmbient: false),
      );
      expect(find.textContaining('Трафик не защищён'), findsNothing);
      controller.toggleConnect();
      await tester.pump(const Duration(seconds: 2));
      expect(controller.status, TunnelStatus.disconnected);
      expect(controller.lastVpnError, contains('Разрешение отклонено'));
      expect(controller.sessionDurationNotifier.value, Duration.zero);
    } finally {
      controller.dispose();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('iOS waits for Network Extension and stops the native tunnel', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final controller = FlozController(seedDemo: false);
    final calls = <MethodCall>[];
    var state = 'disconnected';
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getVpnState') {
        return {
          'state': state,
          'running': state == 'connected',
          'nodeId': 'nl',
        };
      }
      return 'started';
    });
    try {
      controller.settings.haptics = false;
      controller.settings.autoCheckOnConnect = false;
      controller.servers = [
        ServerNode(
          id: 'nl',
          name: 'Test',
          protocol: ProxyProtocol.vless,
          host: 'nl.invalid',
          port: 443,
          rawUri: 'vless://nl.invalid',
        ),
      ];
      controller.activeServerId = 'nl';
      controller.toggleConnect();
      await tester.pump(const Duration(seconds: 2));
      expect(controller.status, TunnelStatus.connecting);
      final args =
          calls.singleWhere((c) => c.method == 'startVpn').arguments as Map;
      expect(args['dnsServer'], controller.settings.dnsServer);
      final config = jsonDecode(args['configJson'] as String) as Map;
      expect(config.containsKey('inbounds'), isFalse);
      expect(config.containsKey('api'), isFalse);
      expect(config['outbounds'][0]['settings']['address'], 'nl.invalid');
      final rules = config['routing']['rules'] as List;
      expect(rules.first['outboundTag'], 'device-dns');
      expect(rules.any((rule) => rule['outboundTag'] == 'api'), isFalse);
      state = 'connected';
      await controller.syncNativeVpnState();
      await tester.pump();
      expect(controller.status, TunnelStatus.connected);
      expect(controller.xrayStatus.packetTunnel, isTrue);
      expect(controller.xrayStatus.httpUp, isFalse);
      controller.toggleConnect();
      await tester.pump();
      expect(controller.status, TunnelStatus.disconnected);
      expect(calls.last.method, 'stopVpn');
      expect(controller.xrayStatus.isReady, isFalse);
    } finally {
      controller.dispose();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('iOS preserves custom routes and rejects missing outbounds', () {
    const raw =
        '{"inbounds":[],"outbounds":[{"protocol":"freedom"}],"routing":{"rules":[]}}';
    final config = jsonDecode(
      XrayConfigBuilder.forPacketTunnel(raw, custom: true),
    );
    expect(config['routing']['rules'], isEmpty);
    expect(config['outbounds'], hasLength(1));
    expect(
      () => XrayConfigBuilder.forPacketTunnel('{}', custom: true),
      throwsFormatException,
    );
  });

  test('only deleting the active server ends the session', () async {
    final controller = FlozController();
    addTearDown(controller.dispose);
    final active = controller.activeServer!.id;
    controller.status = TunnelStatus.connected;
    controller.sessionDurationNotifier.value = const Duration(minutes: 2);
    controller.deleteServer(
      controller.servers.firstWhere((s) => s.id != active).id,
    );
    expect(controller.status, TunnelStatus.connected);
    controller.deleteServer(active);
    expect(controller.status, TunnelStatus.disconnected);
    expect(controller.sessionDurationNotifier.value, Duration.zero);
    expect(controller.activeServerId, isNot(active));
  });

  test(
    'reset clears the timer, selected subscription and cached config',
    () async {
      final controller = FlozController(seedDemo: false);
      addTearDown(controller.dispose);
      controller.selectedSubscriptionId = 'previous';
      controller.cachedXrayJson = '{"old":true}';
      controller.sessionDurationNotifier.value = const Duration(minutes: 2);
      await controller.resetDemoData();
      expect(controller.sessionDurationNotifier.value, Duration.zero);
      expect(controller.selectedSubscriptionId, isNull);
      expect(controller.cachedXrayJson, isNull);
    },
  );
}
