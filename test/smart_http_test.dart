import 'dart:convert';
import 'dart:io';

import 'package:flozvpn_app/services/error_reporter.dart';
import 'package:flozvpn_app/services/subscription_service.dart';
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

  test('SubscriptionService and ErrorReportService route through local Xray proxy when Android VPN is active', () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isVpnRunning') return true;
      if (call.method == 'getSubscriptionDeviceInfo') {
        return {
          'deviceOs': 'Android',
          'osVersion': '16',
          'deviceModel': 'iQOO Z10',
          'androidId': 'test-hwid',
        };
      }
      return null;
    });

    // Spin up a local mock HTTP proxy that serves both GET subscription and POST crash report.
    final proxyServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(proxyServer.close);
    var sawProxyGet = false;
    var sawProxyPost = false;

    proxyServer.listen((HttpRequest req) async {
      if (req.method == 'GET') {
        sawProxyGet = true;
        req.response.statusCode = 200;
        req.response.headers.set('profile-title', 'Proxied Sub');
        req.response.headers.set('subscription-userinfo', 'upload=10; download=20; total=100');
        req.response.write('vless://u@nl.example.com:443#NL');
        await req.response.close();
      } else if (req.method == 'POST') {
        sawProxyPost = true;
        await utf8.decoder.bind(req).join();
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.json;
        req.response.write('{"id":"rep_proxy_1"}');
        await req.response.close();
      }
    });

    // 1) Subscription fetch goes through proxy even for an unreachable external host!
    final sub = await SubscriptionService.fetch(
      'http://blocked-by-isp.invalid/sub',
      group: 'Fallback',
      hwid: 'hwid',
      httpProxyPort: proxyServer.port,
    );
    expect(sawProxyGet, isTrue);
    expect(sub.profileTitle, 'Proxied Sub');
    expect(sub.nodes.length, 1);
    expect(sub.usedBytes, 30);

    // 2) Crash report POST goes through proxy too!
    final reporter = ErrorReportService.instance;
    final prevEndpoint = reporter.endpoint;
    addTearDown(() => reporter.endpoint = prevEndpoint);
    reporter.endpoint = 'http://crash.blocked-by-isp.invalid/api/reports';

    final res = await reporter.sendReport(
      ErrorReportDraft(source: 'test', title: 'T', message: 'M'),
      httpProxyPort: proxyServer.port,
    );
    expect(sawProxyPost, isTrue);
    expect(res.ok, isTrue);
    expect(res.reportId, 'rep_proxy_1');
  });
}
