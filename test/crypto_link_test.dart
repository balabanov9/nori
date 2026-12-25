import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flozvpn_app/services/storage_service.dart';
import 'package:flozvpn_app/services/nori_crypto_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flozvpn_app/state/floz_controller.dart';
import 'package:flozvpn_app/ui/widgets/nori_crypto_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });
  const url = 'https://example.org/sub';
  const config = 'vless://demo@nl.example.org:443#North';
  test('crypt2 is randomized and recipient bound', () async {
    final code = await NoriCryptoLink.deviceCode();
    final link = await NoriCryptoLink.encrypt(content: url, recipient: code);
    expect(
      await NoriCryptoLink.encrypt(content: url, recipient: code),
      isNot(link),
    );
    final result = await NoriCryptoLink.decrypt(uri: link);
    expect(result.content, url);
    expect(result.safeSummary, isNot(contains('example.org')));
    final bad = link.replaceRange(80, 81, link[80] == 'A' ? 'B' : 'A');
    await expectLater(
      NoriCryptoLink.decrypt(uri: bad),
      throwsA(isA<NoriCryptoException>()),
    );
    FlutterSecureStorage.setMockInitialValues({});
    await expectLater(
      NoriCryptoLink.decrypt(uri: link),
      throwsA(isA<NoriCryptoException>()),
    );
    expect(NoriCryptoLink.parseDeepLink('nori://crypt1/AAAA'), isNull);
  });

  test('protected profiles stay sealed across restarts', () async {
    final ctrl = FlozController(seedDemo: false);
    addTearDown(ctrl.dispose);
    final msg = await ctrl.importInput(
      config,
      locked: true,
      customName: 'Север',
    );
    expect(msg, startsWith('Добавлено'));
    expect(ctrl.configForDisplay(), isNot(contains('example.org')));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('floz_servers_v1'), isNot(contains('example.org')));
    final stored = await StorageService().loadOrCreate();
    expect(stored.servers.single.locked, isTrue);
    expect(stored.servers.single.rawUri, config);
    ctrl.servers = stored.servers;
    expect(ctrl.configForDisplay(), 'Защищённый профиль');
  });

  test('official build opens Python and Dart links', () async {
    final payload = await NoriCryptoLink.decrypt(
      uri: 'nori://crypt2/AgCHDT4mAhRQjGf4i4epExzKADbVpSRYB2l8zhKs9GxPI6IlkgFlQr5b-SW6Uy-Tj_iykANkJT12ogJ8hRNq4Bpkffj1ABsZvp_9e99Y9CRMcSAdbmAlS-8y-dPlCjak93bMHgrt0xLezzhqUyPKzjA',
    );
    expect(payload.content, url);
    expect(payload.name, 'Север');
    final link = await NoriCryptoLink.encrypt(content: config);
    expect((await NoriCryptoLink.decrypt(uri: link)).content, config);
  }, skip: const String.fromEnvironment('NORI_CRYPT2_KEY').isEmpty);
  testWidgets('a cancelled deep link leaves the server list unchanged', (
    tester,
  ) async {
    final ctrl = FlozController(seedDemo: false);
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox())),
    );
    final ctx = tester.element(find.byType(Scaffold));
    final result = handleNoriDeepLink(
      ctx,
      ctrl,
      'nori://vless://u@nl.example.com:443#NL',
    );
    await tester.pumpAndSettle();
    expect(find.text('Импортировать'), findsOneWidget);
    expect(ctrl.servers, isEmpty);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(await result, isNull);
    expect(ctrl.servers, isEmpty);
  });

  test('parses nori:// deep links and detects direct single-config URIs', () {
    final enc = NoriCryptoLink.parseDeepLink('nori://crypt2/AAAA');
    expect(enc, isNotNull);
    expect(enc!.isEncrypted, isTrue);

    final direct = NoriCryptoLink.parseDeepLink(
      'nori://import?url=https%3A%2F%2Fexample.com%2Fsub&name=Test',
    );
    expect(direct, isNotNull);
    expect(direct!.isEncrypted, isFalse);
    expect(direct.directPayload!.kind, NoriLinkKind.subscription);
    expect(direct.directPayload!.name, 'Test');

    expect(NoriCryptoLink.isDirectConfigInput('vless://u@h:443#A'), isTrue);
    expect(NoriCryptoLink.isDirectConfigInput('hy2://pw@h:443#B'), isTrue);
    expect(
      NoriCryptoLink.isDirectConfigInput('hysteria2://pw@h:443#C'),
      isTrue,
    );
    expect(NoriCryptoLink.isDirectConfigInput('trojan://pw@h:443#D'), isTrue);
    expect(
      NoriCryptoLink.isDirectConfigInput('vmess://eyJhZGQiOiJoIn0='),
      isTrue,
    );
    expect(
      NoriCryptoLink.isDirectConfigInput('ss://YWVzOjEyMw@h:8388#E'),
      isTrue,
    );
    expect(NoriCryptoLink.isDirectConfigInput('not-a-link'), isFalse);
  });
}
