import 'package:flozvpn_app/theme/festive_season.dart';
import 'package:flozvpn_app/ui/widgets/nori_crypto_sheet.dart';
import 'package:flozvpn_app/ui/widgets/apple_glass_dialog.dart';
import 'package:flozvpn_app/ui/floz_shell.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flozvpn_app/main.dart';
import 'package:flozvpn_app/models/floz_models.dart';
import 'package:flozvpn_app/services/announcement_service.dart';
import 'package:flozvpn_app/services/error_reporter.dart';
import 'package:flozvpn_app/services/link_parser.dart';
import 'package:flozvpn_app/services/service_checker.dart';
import 'package:flozvpn_app/services/update_service.dart';
import 'package:flozvpn_app/services/xray_config.dart';
import 'package:flozvpn_app/state/floz_controller.dart';
import 'package:flozvpn_app/ui/widgets/about_sheet.dart';
import 'package:flozvpn_app/ui/widgets/error_report_sheet.dart';
import 'package:flozvpn_app/ui/widgets/update_sheet.dart';
import 'package:flozvpn_app/ui/screens/routes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadRealFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  final base = '$root/bin/cache/artifacts/material_fonts';
  if (!Directory(base).existsSync()) return;

  final roboto = FontLoader('Roboto');
  for (final file in [
    '$base/Roboto-Regular.ttf',
    '$base/Roboto-Medium.ttf',
    '$base/Roboto-Bold.ttf',
  ]) {
    final f = File(file);
    if (f.existsSync()) {
      final bytes = await f.readAsBytes();
      roboto.addFont(Future.value(ByteData.sublistView(bytes)));
    }
  }
  await roboto.load();

  final iconsFile = File('$base/MaterialIcons-Regular.otf');
  if (iconsFile.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    final bytes = await iconsFile.readAsBytes();
    iconLoader.addFont(Future.value(ByteData.sublistView(bytes)));
    await iconLoader.load();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadRealFonts();
  });

  test('builds fast-connect Xray JSON config with VLESS Reality + RU bypass', () {
    const uri =
        'vless://11111111-1111-1111-1111-111111111111@fi.example.com:443'
        '?security=reality&flow=xtls-rprx-vision&sni=example.com&pbk=abc123&sid=0102&fp=chrome#Финляндия';
    final nodes = LinkParser.parseMany(uri, group: 'Floz');
    expect(nodes.length, 1);
    expect(nodes.first.country, 'FI');
    expect(nodes.first.flow, 'xtls-rprx-vision');
    expect(nodes.first.publicKey, 'abc123');

    final jsonStr = XrayConfigBuilder.buildJson(
      active: nodes.first,
      servers: nodes,
      mode: RoutingMode.rule,
      settings: FlozSettings(muxEnabled: true, tcpFastOpen: true),
    );
    final cfg = jsonDecode(jsonStr) as Map<String, dynamic>;
    final outbounds = cfg['outbounds'] as List<dynamic>;
    final proxy = outbounds.first as Map<String, dynamic>;
    expect(proxy['protocol'], 'vless');
    expect((proxy['mux'] as Map<String, dynamic>)['enabled'], isFalse);
    final sockopt = ((proxy['streamSettings'] as Map<String, dynamic>)['sockopt'])
        as Map<String, dynamic>;
    expect(sockopt['tcpNoDelay'], isTrue);
    expect((cfg['routing'] as Map<String, dynamic>)['domainStrategy'], 'AsIs');
    expect(jsonStr.contains('geosite:category-ru'), isTrue);
    expect(jsonStr.contains('10808'), isTrue);
    expect(jsonStr.contains('10809'), isTrue);

    final parsed = LinkParser.parseMany(jsonStr, group: 'Imported');
    expect(parsed.length, 1);
    expect(parsed.first.protocol, ProxyProtocol.vless);
    expect(parsed.first.publicKey, 'abc123');
  });

  test('parses base64 URI subscription and contains key service targets', () async {
    final enc = base64Encode(utf8.encode(
      'trojan://pw@de.example.com:443#Germany\n'
      'ss://YWVzLTI1Ni1nY206cGFzcw@se.example.com:8388#Sweden',
    ));
    final list = LinkParser.parseMany(enc);
    expect(list.length, 2);
    expect(list[0].protocol, ProxyProtocol.trojan);
    expect(list[1].protocol, ProxyProtocol.shadowsocks);

    final ids = ServiceChecker.defaultTargets.map((e) => e.id).toSet();
    expect(ids.containsAll(['youtube', 'telegram', 'discord', 'chatgpt', 'yandex']), isTrue);

    final m = UpdateManifest.fromJson({
      'enabled': true,
      'version': '0.14',
      'versionCode': 14,
      'size': '24.8 МБ',
      'title': 'Доступно обновление',
      'download_url': 'https://updates.edgegrid.online/dl/nori-v1.0.0.apk',
      'sha256': 'abcd',
      'notes': [
        {'icon': 'speed', 'title': 'Быстрее', 'description': 'Тест'},
      ],
    });
    expect(m.version, '0.14');
    expect(m.isNewerThan(13), isTrue);
    expect(m.isNewerThan(14), isFalse);
    final off = UpdateManifest.fromJson({'enabled': false, 'version': '0.99', 'versionCode': 99});
    expect(off.isNewerThan(1), isFalse);
    expect(m.notes.length, 1);
    expect(m.notes.first.icon, 'speed');

    expect(LinkParser.guessCountry('🇨🇭 Zurich', 'node1.example.com'), 'CH');
    expect(LinkParser.guessCountry('Fast Server', 'node1.free.example.com'), 'GL');
    expect(LinkParser.guessCountry('Европа · Быстрый', 'eu.example.com'), 'EU');
    expect(LinkParser.guessCountry('🇪🇺 Europe', 'node.example.com'), 'EU');

    final tc = FlozController(seedDemo: true);
    expect(await tc.saveCustomXrayJson('{bad'), isNotNull);
    expect(await tc.saveCustomXrayJson('{"hello":1}'), isNotNull);
    expect(await tc.saveCustomXrayJson('{"inbounds":[],"outbounds":[]}'), isNull);
    expect(tc.hasCustomXray, isTrue);
    await tc.clearCustomXrayJson();
    expect(tc.hasCustomXray, isFalse);
    final hy2 = LinkParser.parseMany('hy2://pass123@hy.example.com:443?sni=hy.example.com&pcs=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef&vcn=hy.example.com&up=50&down=100#NL_HY2');
    expect(hy2.length, 1);
    expect(hy2.first.protocol, ProxyProtocol.hysteria2);
    final hyJson = XrayConfigBuilder.buildJson(
      active: hy2.first,
      servers: hy2,
      mode: RoutingMode.rule,
      settings: FlozSettings(),
    );
    expect(hyJson.contains('"protocol": "hysteria"'), isTrue);
    expect(hyJson.contains('"hysteriaSettings"'), isTrue);
    expect(hyJson.contains('"auth": "pass123"'), isTrue);
    expect(hyJson.contains('"h3"'), isTrue);
    expect(hyJson.contains('"pinnedPeerCertSha256"'), isTrue);
    expect(hyJson.contains('"allowInsecure"'), isFalse);
    expect(ProxyProtocol.fromString('hysteria'), ProxyProtocol.hysteria2);
    final hyJsonArray = LinkParser.parseMany(
      '[{"remarks":"#_vcd Финляндия №2","outbounds":[{"tag":"proxy","protocol":"hysteria","settings":{"version":2,"address":"fi.example.com","port":443},"streamSettings":{"network":"hysteria","security":"tls","hysteriaSettings":{"version":2,"auth":"pw2","up":"100 mbps","down":"200 mbps"},"tlsSettings":{"serverName":"fi.example.com","alpn":["h3"]}}}]}]',
      group: 'Sub',
    );
    expect(hyJsonArray.length, 1);
    expect(hyJsonArray.first.name, '#_vcd Финляндия №2');
    expect(hyJsonArray.first.protocol, ProxyProtocol.hysteria2);
    final hyRebuilt = XrayConfigBuilder.buildJson(
      active: hyJsonArray.first,
      servers: hyJsonArray,
      mode: RoutingMode.rule,
      settings: FlozSettings(),
    );
    expect(hyRebuilt.contains('"auth": "pw2"'), isTrue);
    expect(hyRebuilt.contains('"up": "100 mbps"'), isTrue);
    expect(hyRebuilt.contains('"down": "200 mbps"'), isTrue);
    // salamander_finalmask_test: legacy hysteria obfs migrates to Xray v26 finalmask.udp
    final hyLegacy = LinkParser.parseMany(
      'hy2://pw@fi.example.com:6472?sni=fi.example.com&obfs=salamander&obfs-password=obfspw#FI_HY2',
      group: 'Sub',
    );
    final hyLegacyJson = XrayConfigBuilder.buildJson(
      active: hyLegacy.first,
      servers: hyLegacy,
      mode: RoutingMode.rule,
      settings: FlozSettings(),
    );
    expect(hyLegacyJson.contains('"finalmask"'), isTrue);
    expect(hyLegacyJson.contains('"salamander"'), isTrue);
    expect(hyLegacyJson.contains('"obfspw"'), isTrue);

    tc.addBypassDomain('https://*.Avito.ru/catalog?x=1');
    tc.addBypassDomain('https://www.2ip.ru/');
    expect(tc.settings.bypassDomains.contains('2ip.ru'), isTrue);
    final ruleOnlyJson = XrayConfigBuilder.buildJson(
      active: hy2.first,
      servers: hy2,
      mode: RoutingMode.rule,
      settings: FlozSettings(bypassRu: false, blockAds: true, bypassDomains: ['2ip.ru']),
    );
    expect(ruleOnlyJson.indexOf('"domain:2ip.ru"') < ruleOnlyJson.indexOf('geosite:category-ads-all'), isTrue);
    expect(ruleOnlyJson.contains('"77.88.8.8"'), isTrue);
    expect(tc.settings.bypassDomains.contains('avito.ru'), isTrue);
    await tc.deleteSubscription(tc.subscriptions.first);
    expect(tc.subscriptions.isEmpty, isTrue);
    expect(tc.servers.isEmpty, isTrue);
    // URI imports are public. Raw JSON still requires developer mode.
    expect(await tc.importInput('{"outbounds":[]}'), contains('https://'));
    expect(await tc.importInput('vless://u@nl.example.com:443#NL'), startsWith('Добавлено'));
    expect(tc.visibleServers.single.group, 'Вручную');
    // Auto-pick skips operator/reserve nodes even if labeled EU.
    final sfo = ServerNode(
      id: 'sfo_eu_bypass_test',
      name: 'Все операторы (СФО)',
      protocol: ProxyProtocol.vless,
      host: 'sfo.example.com',
      port: 443,
      rawUri: 'vless://u@sfo.example.com:443#EU',
      country: 'EU',
      pingMs: 20,
    );
    final fi = ServerNode(
      id: 'fi_clean_test',
      name: 'Финляндия',
      protocol: ProxyProtocol.vless,
      host: 'fi.example.com',
      port: 443,
      rawUri: 'vless://u@fi.example.com:443#FI',
      country: 'FI',
      pingMs: 55,
    );
    tc.servers = [sfo, fi];
    tc.activeServerId = sfo.id;
    expect(tc.pickFastestNode()?.id, 'fi_clean_test');
    tc.servers = [];
    tc.activeServerId = null;
    expect(tc.servers.isEmpty, isTrue);
    // Regression test: deleting a subscription with mismatched server group clears orphan nodes
    final orphan = ServerNode(
      id: 'orphan_server_test',
      name: 'Orphan NL',
      protocol: ProxyProtocol.vless,
      host: 'nl.example.com',
      port: 443,
      rawUri: 'vless://u@nl.example.com:443#NL',
      group: 'OldProfileTitle',
      uuidOrPass: 'u',
    );
    tc.subscriptions.add(SubscriptionInfo(
      id: 'sub_ren',
      name: 'Моя подписка',
      url: 'https://sub.example.com/key',
      updatedAt: DateTime.now(),
      count: 1,
    ));
    tc.servers.add(orphan);
    await tc.deleteSubscription(tc.subscriptions.first);
    expect(tc.servers.isEmpty, isTrue);
    final sampleAnn = ServiceAnnouncement.fromJson({
      'id': 'ann_test_1',
      'title': 'Техработы',
      'body': 'Обновление серверов',
      'severity': 'warn',
      'createdAt': 1798142000,
    });
    expect(sampleAnn.id, 'ann_test_1');
    expect(sampleAnn.severity, 'warn');
    tc.dispose();
    expect(LinkParser.guessCountry('Италия · Милан', 's1.example.com'), 'IT');
    expect(LinkParser.guessCountry('🇬🇧 London', 'x.example.com'), 'GB');
    final nlNode = ServerNode(
      id: 'nl1',
      name: '🇳🇱Нидерланды (Обход #3 gRPC)',
      protocol: ProxyProtocol.vless,
      host: 'nl.example.com',
      port: 443,
      rawUri: '',
    );
    expect(nlNode.displayName, 'Нидерланды (Обход #3 gRPC)');
  });

  test('sanitizes VPN secrets, keeps dev mode hidden by default, builds safe JSON', () {
    const raw =
        'Failed loading https://nori.example/sub/my-secret-token?auth=123 with '
        'vless://11111111-1111-1111-1111-111111111111@fi.example.com:443?pbk=SECRET_PBK '
        'id=aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
    final clean = ErrorSanitizer.scrub(raw);
    expect(clean.contains('my-secret-token'), isFalse);
    expect(clean.contains('SECRET_PBK'), isFalse);
    expect(clean.contains('11111111-1111-1111-1111-111111111111'), isFalse);
    expect(clean.contains('aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'), isFalse);
    expect(clean.contains('[КЛЮЧ СКРЫТ]'), isTrue);
    expect(clean.contains('[ССЫЛКА СКРЫТА]'), isTrue);
    expect(clean.contains('[UUID]'), isTrue);

    final draft = ErrorReportDraft.previewSample();
    final json = draft.toJson();
    expect(json['appVersion'], FlozAppInfo.version);
    expect(json['source'], 'test');
    expect((json['message'] as String).contains('demo-secret-key'), isFalse);
    expect(FlozAppInfo.companyNumber, 'MIT');
    expect(ErrorReportService.instance.devModeEnabled, isFalse);
    expect(ErrorReportService.defaultEndpoint, 'https://crash.edgegrid.online/api/reports');
  });

  Future<void> pumpPhone(
    WidgetTester tester,
    FlozController ctrl, {
    int tab = 0,
  }) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      FlozVpnApp(
        key: ValueKey('floz_$tab'),
        controller: ctrl,
        initialTab: tab,
        animateAmbient: false,
      ),
    );
    final ctx = tester.element(find.byType(FlozVpnApp));
    await tester.runAsync(() async {
      await precacheImage(const AssetImage('assets/images/logo.png'), ctx);
    });
    await tester.pumpAndSettle();
  }

  testWidgets('encryptor uses the app Material localizations', (tester) async {
    final ctrl = FlozController();
    addTearDown(ctrl.dispose);
    await pumpPhone(tester, ctrl, tab: 4);
    final ctx = tester.element(find.byType(Scaffold).first);
    final sheet = showNoriEncryptSheet(ctx);
    await tester.pumpAndSettle();
    expect(find.text('Создать защищённую ссылку'), findsOneWidget);
    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    await sheet;
  });

  testWidgets('favorite survives storage and refresh without selecting a node', (tester) async {
    final ctrl = FlozController();
    addTearDown(ctrl.dispose);
    await pumpPhone(tester, ctrl, tab: 1);
    final selected = ctrl.activeServerId;
    await tester.tap(find.byTooltip('В избранное').first);
    await tester.pumpAndSettle();
    final saved = ctrl.visibleServers.singleWhere((s) => s.favorite);
    expect(ctrl.activeServerId, selected);
    final restored = ServerNode.fromJson(saved.toJson());
    expect(restored.favorite, isTrue);
    final refreshed = ServerNode.fromJson({...saved.toJson(), 'id': 'new', 'favorite': false});
    FlozController.restoreFavorites([restored], [refreshed]);
    expect(refreshed.favorite, isTrue);
    await tester.tap(find.text('Избранное'));
    await tester.pumpAndSettle();
    expect(find.text('ДОСТУПНЫЕ СЕРВЕРЫ · 1'), findsOneWidget);
    await tester.tap(find.text('А–Я'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Убрать из избранного'), findsOneWidget);
  });

  testWidgets('one profile header, mixed subscription and manual round trip', (tester) async {
    final ctrl = FlozController();
    addTearDown(ctrl.dispose);
    final sub = ctrl.subscriptions.single;
    final personal = LinkParser.parseMany('vless://p@pl.example:443#PL', group: 'Вручную').single;
    ctrl.servers.add(personal);
    await pumpPhone(tester,ctrl);
    expect(find.textContaining('Личные конфиги ·'), findsNothing);
    expect(find.text('Профили'), findsOneWidget);
    await tester.tap(find.text('Профили'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PL').last);
    await tester.pumpAndSettle();
    expect(find.text('Личные конфиги · 1/1'), findsOneWidget);
    expect(find.text(sub.name),findsNothing);
    expect(ctrl.visibleServers.single.id,personal.id);
    await tester.tap(find.text('Личные конфиги · 1/1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(sub.name).last);
    await tester.pumpAndSettle();
    expect(find.text('Профили'),findsOneWidget);
    expect(find.textContaining('Личные конфиги ·'),findsNothing);
    expect(ctrl.visibleServers.length,sub.count);
  });

  testWidgets('renders all 12 public-clean Nori golden screenshots', (tester) async {
    final c1 = FlozController();
    await pumpPhone(tester, c1, tab: 0);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/01_home_off.png'),
    );

    c1.status = TunnelStatus.connected;
    c1.sessionDuration = const Duration(minutes: 18, seconds: 42);
    c1.loadSampleCheckPreview();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/02_home_on.png'),
    );
    c1.dispose();

    final c2 = FlozController();
    await pumpPhone(tester, c2, tab: 1);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/03_locations.png'),
    );
    c2.dispose();

    final c3 = FlozController();
    c3.loadSampleCheckPreview();
    await pumpPhone(tester, c3, tab: 2);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/04_checks.png'),
    );
    c3.dispose();

    final c4 = FlozController();
    await pumpPhone(tester, c4, tab: 3);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/05_routes.png'),
    );
    c4.dispose();

    final c5 = FlozController();
    await pumpPhone(tester, c5, tab: 4);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/06_settings.png'),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -1400));
    await tester.pumpAndSettle();
    // Verify developer items stay strictly hidden in public mode
    expect(find.text('Сервер отчётов'), findsNothing);
    expect(find.text('Превью окна обновления'), findsNothing);
    expect(find.text('Проверить окно ошибки'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/06b_settings_bottom.png'),
    );
    c5.dispose();

    final c6 = FlozController();
    await pumpPhone(tester, c6, tab: 0);
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/07_import_sheet.png'),
    );
    final popCtx = tester.element(find.byType(Scaffold));
    Navigator.of(popCtx).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    c6.dispose();

    final c7 = FlozController();
    await pumpPhone(tester, c7, tab: 0);
    final ctx = tester.element(find.byType(Scaffold));
    // ignore: unawaited_futures
    showFlozUpdateSheet(ctx);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 460));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/08_update_sheet.png'),
    );
    Navigator.of(ctx).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    c7.dispose();

    final c8 = FlozController(seedDemo: false);
    await pumpPhone(tester, c8, tab: 0);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/09_empty_home.png'),
    );
    c8.dispose();

    final c9 = FlozController();
    await pumpPhone(tester, c9, tab: 0);
    final eCtx = tester.element(find.byType(Scaffold));
    // ignore: unawaited_futures
    showFlozErrorReportSheet(
      eCtx,
      draft: ErrorReportDraft.previewSample(
        deviceInfo: {
          'platform': 'Android',
          'manufacturer': 'vivo',
          'model': 'iQOO Z10',
          'osVersion': 'Android 15',
          'sdkInt': '35',
          'abis': 'arm64-v8a',
        },
        appContext: c9.buildSafeErrorContext(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 440));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/10_error_sheet.png'),
    );
    Navigator.of(eCtx).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    c9.dispose();

    final c10 = FlozController();
    await pumpPhone(tester, c10, tab: 4);
    final aCtx = tester.element(find.byType(Scaffold));
    // ignore: unawaited_futures
    showFlozAboutSheet(aCtx);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 440));
    expect(find.textContaining('Flutter · Dart'), findsNothing);
    expect(find.textContaining('FLUTTER EDITION'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/11_about_sheet.png'),
    );
    Navigator.of(aCtx).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    c10.dispose();
    await tester.binding.setSurfaceSize(const Size(393, 852));
    final c12 = FlozController(seedDemo: true);
    await tester.pumpWidget(FlozVpnApp(controller: c12, initialTab: 3, animateAmbient: false));
    await tester.pumpAndSettle();
    showFlozConfigSheet(
      tester.element(find.byType(RoutesScreen)),
      c12,
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/12_config_sheet.png'),
    );

  });

  test('autopick_never_nd_test: never selects unreachable or n/a nodes', () {
    final ctrl = FlozController(seedDemo: false);
    final dead = ServerNode(
      id: 'dead',
      name: 'Германия',
      country: 'DE',
      protocol: ProxyProtocol.vless,
      host: '1.1.1.1',
      port: 443,
      uuidOrPass: 'u',
      group: 'Sub',
      rawUri: 'vless://u@1.1.1.1:443#DE',
      pingMs: -1,
    );
    final sfo = ServerNode(
      id: 'sfo',
      name: 'Все операторы (СФО)',
      country: 'EU',
      protocol: ProxyProtocol.vless,
      host: '2.2.2.2',
      port: 443,
      uuidOrPass: 'u',
      group: 'Sub',
      rawUri: 'vless://u@2.2.2.2:443#SFO',
      pingMs: 40,
    );
    final nl = ServerNode(
      id: 'nl',
      name: 'Нидерланды',
      country: 'NL',
      protocol: ProxyProtocol.vless,
      host: '3.3.3.3',
      port: 443,
      uuidOrPass: 'u',
      group: 'Sub',
      rawUri: 'vless://u@3.3.3.3:443#NL',
      pingMs: 120,
    );
    ctrl.servers = [dead];
    ctrl.activeServerId = 'dead';
    expect(ctrl.pickFastestNode(), isNull);
    ctrl.servers = [dead, sfo, nl];
    expect(ctrl.pickFastestNode()?.id, 'nl');
    ctrl.servers = [dead, sfo];
    expect(ctrl.pickFastestNode()?.id, 'sfo');
  });

  testWidgets('swipe_tabs_test: horizontal swipe switches shell tabs', (tester) async {
    final ctrl = FlozController(seedDemo: true);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: FlozShell(ctrl: ctrl, initialIndex: 0, animateAmbient: false),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('tab_0')), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-420, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab_1')), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(420, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab_0')), findsOneWidget);
  });

  testWidgets('apple_dialog_golden_test: renders iOS 26 sapphire glass dialog', (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = FlozController(seedDemo: true);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Stack(
          children: [
            FlozShell(ctrl: ctrl, initialIndex: 0, animateAmbient: false),
            Container(color: const Color(0x9E020604)),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 332),
                  child: FlozAppleGlassCard(
                    title: 'Добро пожаловать в Nori',
                    message:
                        'Независимый open-source VPN-клиент на базе Xray-core. Лицензия MIT.',
                    secondaryLabel: 'О приложении',
                    onSecondary: () {},
                    primaryLabel: 'Понятно',
                    onPrimary: () {},
                    leading: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0x2838BDF8),
                        border: Border.all(color: const Color(0x6038BDF8)),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.info_outline_rounded,
                        size: 19,
                        color: Color(0xFFBAE6FD),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/apple_dialog_preview.png'),
    );
  });

  test('v39_core_tuning_test: bufferSize, error log, smart QUIC & HY2 Brutal', () {
    final s = FlozSettings(blockQuic: true, hy2UpMbps: 50, hy2DownMbps: 200);
    final vless = ServerNode(
      id: 'v1',
      name: 'NL',
      country: 'NL',
      protocol: ProxyProtocol.vless,
      host: 'nl.example.com',
      port: 443,
      uuidOrPass: '00000000-0000-0000-0000-000000000001',
      group: 'Sub',
      rawUri: 'vless://00000000-0000-0000-0000-000000000001@nl.example.com:443#NL',
    );
    final vJson = jsonDecode(XrayConfigBuilder.buildJson(
      active: vless,
      servers: [vless],
      mode: RoutingMode.rule,
      settings: s,
      pretty: false,
    )) as Map<String, dynamic>;
    expect(vJson['log']['loglevel'], 'error');
    expect(vJson['policy']['levels']['0']['bufferSize'], 128);
    expect(vJson['policy']['levels']['0']['handshake'], 5);
    expect(vJson['policy']['levels']['0'].containsKey('statsUserUplink'), isFalse);
    final vRules = (vJson['routing']['rules'] as List).cast<Map<String, dynamic>>();
    expect(
      vRules.any((r) => r['network'] == 'udp' && r['port'] == '443' && r['outboundTag'] == 'block'),
      isTrue,
    );

    final hy2 = ServerNode(
      id: 'h1',
      name: 'FI HY2',
      country: 'FI',
      protocol: ProxyProtocol.hysteria2,
      host: 'fi.example.com',
      port: 6472,
      uuidOrPass: 'pw',
      group: 'Sub',
      rawUri: 'hy2://pw@fi.example.com:6472?sni=fi.example.com#FI',
    );
    final hJson = jsonDecode(XrayConfigBuilder.buildJson(
      active: hy2,
      servers: [hy2],
      mode: RoutingMode.rule,
      settings: s,
      pretty: false,
    )) as Map<String, dynamic>;
    final hRules = (hJson['routing']['rules'] as List).cast<Map<String, dynamic>>();
    expect(
      hRules.any((r) => r['network'] == 'udp' && r['port'] == '443' && r['outboundTag'] == 'block'),
      isFalse,
    );
    final hySet = hJson['outbounds'][0]['streamSettings']['hysteriaSettings'] as Map<String, dynamic>;
    expect(hySet['up'], '50 mbps');
    expect(hySet['down'], '200 mbps');
  });

  test('v113_fragment_and_interval_test: anti-DPI fragment skips HY2 and clamps interval', () {
    final sOff = FlozSettings(fragmentMode: 'off');
    final sStrong = FlozSettings(fragmentMode: 'strong');
    final vless = ServerNode(
      id: 'v1',
      name: 'DE',
      protocol: ProxyProtocol.vless,
      host: 'example.com',
      port: 443,
      rawUri: 'vless://00000000-0000-0000-0000-000000000000@example.com:443?security=reality&pbk=abc&sid=12#DE',
      group: 'T',
      country: 'DE',
      network: 'tcp',
      security: 'reality',
      uuidOrPass: '00000000-0000-0000-0000-000000000000',
      publicKey: 'abc',
      shortId: '12',
    );
    final offCfg = jsonDecode(XrayConfigBuilder.buildJson(
      active: vless, servers: [vless], mode: RoutingMode.rule, settings: sOff,
    )) as Map<String, dynamic>;
    expect((offCfg['outbounds'] as List).any((o) => o['tag'] == 'fragment'), isFalse);

    final onCfg = jsonDecode(XrayConfigBuilder.buildJson(
      active: vless, servers: [vless], mode: RoutingMode.rule, settings: sStrong,
    )) as Map<String, dynamic>;
    final outs = onCfg['outbounds'] as List;
    expect(outs.any((o) => o['tag'] == 'fragment-reality'), isTrue);
    expect(outs.first['streamSettings']['sockopt']['dialerProxy'], 'fragment-reality');

    final hy2 = ServerNode(
      id: 'h1',
      name: 'FI HY2',
      protocol: ProxyProtocol.hysteria2,
      host: 'example.com',
      port: 6472,
      rawUri: 'hy2://pass@example.com:6472?sni=example.com#FI',
      group: 'T',
      country: 'FI',
      network: 'hysteria',
      security: 'tls',
      uuidOrPass: 'pass',
    );
    final hyCfg = jsonDecode(XrayConfigBuilder.buildJson(
      active: hy2, servers: [hy2], mode: RoutingMode.rule, settings: sStrong,
    )) as Map<String, dynamic>;
    expect((hyCfg['outbounds'] as List).any((o) => o['tag'] == 'fragment'), isFalse);

    final sub = SubscriptionInfo.fromJson({'id': 's', 'name': 'N', 'url': 'https://x', 'updateIntervalHours': 999});
    expect(sub.updateIntervalHours, 168);
  });

  test('v21_xray_stability_test: REALITY fragment 1-3, TLS fragment tlshello, UseIPv4 & observatory', () {
    final realityNode = ServerNode(
      id: 'r1',
      name: 'DE Reality',
      protocol: ProxyProtocol.vless,
      host: 'de.example.com',
      port: 443,
      rawUri: 'vless://11111111-1111-1111-1111-111111111111@de.example.com:443?security=reality&pbk=pub&sid=ab&sni=example.com&flow=xtls-rprx-vision#DE',
      group: 'sub',
      country: 'DE',
      network: 'tcp',
      security: 'reality',
      sni: 'example.com',
      uuidOrPass: '11111111-1111-1111-1111-111111111111',
      flow: 'xtls-rprx-vision',
      publicKey: 'pub',
      shortId: 'ab',
      fingerprint: 'chrome',
    );
    final tlsNode = ServerNode(
      id: 't1',
      name: 'NL TLS',
      protocol: ProxyProtocol.vless,
      host: 'nl.example.com',
      port: 443,
      rawUri: 'vless://22222222-2222-2222-2222-222222222222@nl.example.com:443?security=tls&type=ws&sni=nl.example.com#NL',
      group: 'sub',
      country: 'NL',
      network: 'ws',
      security: 'tls',
      sni: 'nl.example.com',
      uuidOrPass: '22222222-2222-2222-2222-222222222222',
      fingerprint: 'chrome',
    );
    final settings = FlozSettings(fragmentMode: 'soft');
    final cfg = jsonDecode(XrayConfigBuilder.buildJson(
      active: realityNode,
      servers: [realityNode, tlsNode],
      failoverNodes: [realityNode, tlsNode],
      mode: RoutingMode.rule,
      settings: settings,
      pretty: false,
    )) as Map<String, dynamic>;

    final outbounds = (cfg['outbounds'] as List).cast<Map<String, dynamic>>();
    final proxy0 = outbounds.firstWhere((o) => o['tag'] == 'proxy_0');
    final proxy1 = outbounds.firstWhere((o) => o['tag'] == 'proxy_1');
    final fragReal = outbounds.firstWhere((o) => o['tag'] == 'fragment-reality');
    final fragTls = outbounds.firstWhere((o) => o['tag'] == 'fragment');

    expect(proxy0['streamSettings']['sockopt']['dialerProxy'], 'fragment-reality');
    expect(proxy0['streamSettings']['sockopt']['domainStrategy'], 'UseIPv4');
    expect(proxy1['streamSettings']['sockopt']['dialerProxy'], 'fragment');
    expect(fragReal['settings']['fragment']['packets'], '1-3');
    expect(fragTls['settings']['fragment']['packets'], 'tlshello');

    final obs = cfg['burstObservatory']['pingConfig'] as Map<String, dynamic>;
    expect(obs.containsKey('connectivity'), isFalse);
    expect(cfg['policy']['levels']['0']['connIdle'], 180);
    expect(cfg['dns']['disableCache'], isFalse);
  });

  test('v21_festive_season_test: New Year mode activates strictly in December', () {
    FestiveSeason.debugOverride = null;
    expect(FestiveSeason.isDecember(DateTime(2026, 12, 1)), isTrue);
    expect(FestiveSeason.isDecember(DateTime(2026, 12, 31, 23, 59)), isTrue);
    expect(FestiveSeason.isDecember(DateTime(2027, 1, 1, 0, 0)), isFalse);
    expect(FestiveSeason.isDecember(DateTime(2026, 11, 30, 23, 59)), isFalse);
    expect(FestiveSeason.isDecember(DateTime(2026, 7, 15)), isFalse);
  });

  test('v22_anti_tspu_fingerprint_test: replaces TSPU-flagged qq/360 fingerprints with randomized', () {
    final settings = FlozSettings();
    final qqNode = ServerNode(
      id: 'qq1',
      name: 'QQ REALITY',
      protocol: ProxyProtocol.vless,
      host: 'de.example.com',
      port: 443,
      rawUri: 'vless://11111111-1111-1111-1111-111111111111@de.example.com:443?security=reality&sni=example.com&pbk=abc&fp=qq#QQ',
      group: 'Вручную',
      network: 'tcp',
      security: 'reality',
      sni: 'example.com',
      uuidOrPass: '11111111-1111-1111-1111-111111111111',
      publicKey: 'abc',
      fingerprint: 'qq',
    );
    final cfg = jsonDecode(
      XrayConfigBuilder.buildJson(
        active: qqNode,
        servers: [qqNode],
        mode: RoutingMode.rule,
        settings: settings,
        pretty: false,
      ),
    ) as Map<String, dynamic>;
    final proxy = (cfg['outbounds'] as List).first as Map<String, dynamic>;
    expect(proxy['streamSettings']['realitySettings']['fingerprint'], 'randomized');
  });

  test('v24_utls_and_hy2_quicparams_test: uTLS override and Xray v26 HY2 quicParams + udphop', () {
    final s = FlozSettings(
      tlsFingerprint: 'firefox',
      hy2UpMbps: 40,
      hy2DownMbps: 150,
    );
    final vless = ServerNode(
      id: 'v24_1',
      name: 'DE',
      protocol: ProxyProtocol.vless,
      host: 'de.example.com',
      port: 443,
      rawUri: 'vless://11111111-1111-1111-1111-111111111111@de.example.com:443?security=reality&sni=example.com&pbk=abc&fp=chrome#DE',
      group: 'Вручную',
      network: 'tcp',
      security: 'reality',
      sni: 'example.com',
      uuidOrPass: '11111111-1111-1111-1111-111111111111',
      publicKey: 'abc',
      fingerprint: 'chrome',
    );
    final vCfg = jsonDecode(XrayConfigBuilder.buildJson(
      active: vless,
      servers: [vless],
      mode: RoutingMode.rule,
      settings: s,
      pretty: false,
    )) as Map<String, dynamic>;
    final vProxy = (vCfg['outbounds'] as List).first as Map<String, dynamic>;
    expect(vProxy['streamSettings']['realitySettings']['fingerprint'], 'firefox');

    final hy2 = ServerNode(
      id: 'v24_2',
      name: 'FI HY2 Hop',
      protocol: ProxyProtocol.hysteria2,
      host: 'fi.example.com',
      port: 443,
      uuidOrPass: 'secret',
      group: 'Вручную',
      rawUri: 'hy2://secret@fi.example.com:443?sni=fi.example.com&obfs=salamander&obfs-password=obfs1&mport=20000-50000#FI',
    );
    final hCfg = jsonDecode(XrayConfigBuilder.buildJson(
      active: hy2,
      servers: [hy2],
      mode: RoutingMode.rule,
      settings: s,
      pretty: false,
    )) as Map<String, dynamic>;
    final hProxy = (hCfg['outbounds'] as List).first as Map<String, dynamic>;
    final fm = hProxy['streamSettings']['finalmask'] as Map<String, dynamic>;
    expect(fm['quicParams']['congestion'], 'brutal');
    expect(fm['quicParams']['brutalUp'], '40 mbps');
    expect(fm['quicParams']['brutalDown'], '150 mbps');
    final udpMasks = (fm['udp'] as List).cast<Map<String, dynamic>>();
    expect(udpMasks.any((m) => m['type'] == 'salamander'), isTrue);
    expect(
      udpMasks.any((m) => m['type'] == 'udphop' && m['settings']['remotePorts'] == '20000-50000'),
      isTrue,
    );
  });
}
