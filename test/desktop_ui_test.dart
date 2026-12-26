import 'dart:io';

import 'package:flozvpn_app/models/floz_models.dart';
import 'package:flozvpn_app/services/clash_yaml_parser.dart';
import 'package:flozvpn_app/services/mihomo_config.dart';
import 'package:flozvpn_app/services/mihomo_models.dart';
import 'package:flozvpn_app/state/floz_controller.dart';
import 'package:flozvpn_app/theme/floz_theme.dart';
import 'package:flozvpn_app/ui/desktop/desktop_dialogs.dart';
import 'package:flozvpn_app/ui/desktop/desktop_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadRealFonts() async {
  final loader = FontLoader('Roboto');
  const candidates = [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    r'C:\Windows\Fonts\segoeui.ttf',
    r'C:\Windows\Fonts\segoeuib.ttf',
    r'C:\Windows\Fonts\arial.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
    '/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf',
    '/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf',
  ];
  for (final path in candidates) {
    final f = File(path);
    if (f.existsSync()) {
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
  }
  await loader.load();

  final iconLoader = FontLoader('MaterialIcons');
  final iconCandidates = [
    if (Platform.environment['FLUTTER_ROOT'] != null)
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.ttf',
  ];
  for (final path in iconCandidates) {
    final f = File(path);
    if (f.existsSync()) {
      final bytes = await f.readAsBytes();
      iconLoader.addFont(Future.value(ByteData.sublistView(bytes)));
      break;
    }
  }
  await iconLoader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadRealFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('ClashYamlParser parses VLESS REALITY and Hysteria2 proxies cleanly', () {
    const sampleYaml = '''
proxies:
  - name: "FI · Helsinki REALITY"
    type: vless
    server: fi.example.com
    port: 443
    uuid: 11111111-2222-3333-4444-555555555555
    tls: true
    servername: yahoo.com
    flow: xtls-rprx-vision
    client-fingerprint: chrome
    reality-opts:
      public-key: pubkey123
      short-id: ab12
  - name: "NL · Amsterdam HY2"
    type: hysteria2
    server: nl.example.com
    port: 8443
    password: secret-password
    sni: nl.example.com
''';
    final nodes = ClashYamlParser.parse(sampleYaml, group: 'Clash Sub');
    expect(nodes.length, 2);
    expect(nodes[0].protocol, ProxyProtocol.vless);
    expect(nodes[0].security, 'reality');
    expect(nodes[0].publicKey, 'pubkey123');
    expect(nodes[0].country, 'FI');
    expect(nodes[1].protocol, ProxyProtocol.hysteria2);
    expect(nodes[1].port, 8443);
    expect(nodes[1].country, 'NL');
  });

  test('MihomoConfigBuilder generates valid YAML with TUN, DNS, groups, and RU rules', () {
    final ctrl = FlozController(seedDemo: true);
    final realNodes = ctrl.servers
        .map((s) => ServerNode.fromJson({...s.toJson(), 'isDemo': false}))
        .toList();
    final yaml = MihomoConfigBuilder.buildYaml(
      nodes: realNodes,
      active: realNodes.first,
      mode: RoutingMode.rule,
      settings: ctrl.settings,
      mixedPort: 10809,
      apiPort: 9097,
      apiSecret: 'secret-token',
      enableTun: true,
    );
    expect(yaml, contains('mixed-port: 10809'));
    expect(yaml, contains('external-controller: 127.0.0.1:9097'));
    expect(yaml, contains('unified-delay: true'));
    expect(yaml, contains('enable: true'));
    expect(yaml, contains('name: PROXY'));
    expect(yaml, contains('name: AUTO'));
    expect(yaml, contains('GEOSITE,category-ru,DIRECT'));
    expect(yaml, contains('MATCH,PROXY'));
  });

  testWidgets('compact Windows layout supports all tabs and long profiles', (tester) async {
    tester.view.physicalSize = const Size(900, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ctrl = FlozController();
    addTearDown(ctrl.dispose);
    ctrl.status = TunnelStatus.connected;
    ctrl.routingMode = RoutingMode.direct;
    for (var i = 0; i < 6; i++) {
      ctrl.subscriptions.add(SubscriptionInfo(
        id: 's$i', name: 'Очень длинное название подписки $i',
        url: 'https://test.invalid/$i', updatedAt: DateTime.now(), count: 2,
      ));
    }
    for (final tab in [0,1,2,3,4,5]) {
      await tester.pumpWidget(MaterialApp(
        theme: FlozTheme.dark(),
        home: NoriDesktopShell(key: ValueKey(tab), ctrl: ctrl,
          initialIndex: tab, enableNativeWindow:false,
          previewConnections: MihomoConnectionsSnapshot.empty),
      ));
      await tester.pump(const Duration(milliseconds:300));
      if (tab == 0) {
        expect(find.text('Напрямую · без прокси'), findsOneWidget);
        for (final label in ['Свернуть панель', 'Развернуть панель']) {
          await tester.tap(find.byTooltip(label));
          await tester.pump();
          for (var frame = 0; frame < 20; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
        }
        ctrl.sessionDownBytes = 8 * 1024 * 1024;
        ctrl.trafficHistoryNotifier.value = [(1, 2), (3, 4)];
        await tester.pump();
        expect(find.textContaining('За сессию: ↓ 8.0 МБ'), findsOneWidget);
      }
      if (tab == 1) {
        await tester.tap(find.byTooltip('Выбрать профиль'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds:400));
        await tester.tap(find.ancestor(
          of: find.textContaining('подписки 2 (2)'),
          matching: find.byType(CheckedPopupMenuItem<Object>),
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds:400));
        expect(ctrl.primarySub?.id,'s2');
      }
    }
  });

  testWidgets('renders 4 macOS-style Nori Desktop screenshots (1160x740)', (tester) async {
    tester.view.physicalSize = const Size(1160, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ctrl = FlozController(seedDemo: true);
    ctrl.status = TunnelStatus.connected;
    ctrl.sessionDuration = const Duration(hours: 1, minutes: 24, seconds: 18);
    ctrl.sessionDurationNotifier.value = ctrl.sessionDuration;
    ctrl.sessionDownBytes = 428 * 1024 * 1024;
    ctrl.sessionUpBytes = 54 * 1024 * 1024;
    ctrl.liveSpeedNotifier.value = (14 * 1024 * 1024, 2150 * 1024);
    ctrl.servers[0].favorite = true;
    ctrl.servers[1].favorite = true;
    // Realistic wave sparkline data for Home screenshot
    final hist = <(int, int)>[];
    for (int i = 0; i < 40; i++) {
      final d = (3200 + ((i * 731 + (i % 5) * 1400) % 12500)) * 1024;
      final u = (420 + ((i * 219 + (i % 3) * 410) % 2400)) * 1024;
      hist.add((d, u));
    }
    ctrl.trafficHistoryNotifier.value = hist;

    final previewConns = MihomoConnectionsSnapshot(
      downloadTotal: 428 * 1024 * 1024,
      uploadTotal: 54 * 1024 * 1024,
      connections: [
        MihomoConnection(
          id: 'c1',
          host: 'rr3---sn-4g5e6ns7.googlevideo.com',
          port: '443',
          network: 'TCP',
          process: 'chrome.exe',
          rule: 'MATCH',
          chains: const ['PROXY', 'FI · Хельсинки'],
          upload: 1240 * 1024,
          download: 184 * 1024 * 1024,
          start: DateTime(2026, 12, 26, 1, 10),
        ),
        MihomoConnection(
          id: 'c2',
          host: 'gateway.discord.gg',
          port: '443',
          network: 'TCP',
          process: 'Discord.exe',
          rule: 'MATCH',
          chains: const ['PROXY', 'FI · Хельсинки'],
          upload: 4200 * 1024,
          download: 28 * 1024 * 1024,
          start: DateTime(2026, 12, 26, 1, 12),
        ),
        MihomoConnection(
          id: 'c3',
          host: 'venus.web.telegram.org',
          port: '443',
          network: 'TCP',
          process: 'Telegram.exe',
          rule: 'MATCH',
          chains: const ['PROXY', 'FI · Хельсинки'],
          upload: 890 * 1024,
          download: 14 * 1024 * 1024,
          start: DateTime(2026, 12, 26, 1, 14),
        ),
        MihomoConnection(
          id: 'c4',
          host: 'api.yandex.ru',
          port: '443',
          network: 'TCP',
          process: 'browser.exe',
          rule: 'DOMAIN-SUFFIX(ru)',
          chains: const ['DIRECT'],
          upload: 120 * 1024,
          download: 640 * 1024,
          start: DateTime(2026, 12, 26, 1, 16),
        ),
        MihomoConnection(
          id: 'c5',
          host: 'doubleclick.net',
          port: '443',
          network: 'TCP',
          process: 'chrome.exe',
          rule: 'GEOSITE(category-ads-all)',
          chains: const ['REJECT'],
          upload: 0,
          download: 0,
          start: DateTime(2026, 12, 26, 1, 18),
        ),
      ],
    );

    Future<void> snap(int tab, String file) async {
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: FlozTheme.dark(),
          home: NoriDesktopShell(
            key: ValueKey('desktop_tab_$tab'),
            ctrl: ctrl,
            initialIndex: tab,
            enableNativeWindow: false,
            previewConnections: previewConns,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(NoriDesktopShell), findsOneWidget);
      if (Platform.isLinux) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/desktop/$file'),
        );
      }
    }

    await snap(0, 'desktop_01_home.png');
    await snap(1, 'desktop_02_locations.png');
    await snap(2, 'desktop_03_connections.png');
    await snap(5, 'desktop_04_settings.png');

    // 5th screenshot: macOS Liquid Glass Import Dialog floating over the app
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: FlozTheme.dark(),
        home: NoriDesktopShell(
          key: const ValueKey('desktop_tab_dialog'),
          ctrl: ctrl,
          initialIndex: 0,
          enableNativeWindow: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 180));
    final ctx = tester.element(find.byType(NoriDesktopShell));
    showMacImportDialog(ctx, ctrl);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Добавить профиль'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/desktop/desktop_05_dialog.png'),
      );
    }
    Navigator.of(ctx).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 6th screenshot: macOS Liquid Glass Admin Confirm Alert Dialog
    showMacConfirmDialog(
      ctx,
      icon: Icons.admin_panel_settings_rounded,
      title: 'Нужны права администратора',
      message: 'Режим TUN (WinTUN) создаёт виртуальный сетевой адаптер Windows. Перезапустить Nori с правами администратора?',
      confirmLabel: 'Перезапустить',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Нужны права администратора'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/desktop/desktop_06_confirm.png'),
      );
    }

    // 7th screenshot: collapsed macOS sidebar (FlClashX-style compact dock)
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: FlozTheme.dark(),
        home: NoriDesktopShell(
          key: const ValueKey('desktop_tab_collapsed'),
          ctrl: ctrl,
          initialIndex: 0,
          initialSidebarCollapsed: true,
          enableNativeWindow: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(NoriDesktopShell), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/desktop/desktop_07_collapsed.png'),
      );
    }
  });
}
