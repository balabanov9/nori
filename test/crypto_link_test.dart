import 'package:flozvpn_app/services/nori_crypto_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flozvpn_app/state/floz_controller.dart';
import 'package:flozvpn_app/ui/widgets/nori_crypto_sheet.dart';

void main() {
  test('decrypts a Python CLI fixture at production iteration count', () async {
    final payload = await NoriCryptoLink.decrypt(
      uri: 'nori://crypt1/Aad8xPKm1owp64D-x9ZkQ8ELi1FfTzy3YiwKTHH88n4ojE9PmEzKeFWGTabInS56Eh0d8qZojktmXtRNbOaXZmuvY8AWc1S4TIDkBRSKXzulvxmHuJ68bq3jq0ADeWezOBvlpI8-N1Aq6lPPGA',
      password: 'тест-interop',
    );
    expect(payload.content, 'https://example.org/sub');
    expect(payload.name, 'Север');
  });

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

  test('round-trips subscription URL through nori://crypt1/ AES-256-GCM', () async {
    const url =
        'https://sub.example.com/api/v1/client/subscribe?token=secret123';
    const pwd = 'correct-horse-battery-staple';
    final encrypted = await NoriCryptoLink.encrypt(
      content: url,
      password: pwd,
      name: 'Моя подписка',
      label: 'Nori Sub',
      iterations:
          2000, // fast unit-test iteration count; production default is 200 000
    );

    expect(encrypted, startsWith('nori://crypt1/'));
    expect(encrypted, endsWith('#Nori%20Sub'));
    expect(encrypted.contains('secret123'), isFalse);

    final decrypted = await NoriCryptoLink.decrypt(
      uri: encrypted,
      password: pwd,
      iterations: 2000,
    );
    expect(decrypted.kind, NoriLinkKind.subscription);
    expect(decrypted.content, url);
    expect(decrypted.name, 'Моя подписка');
    expect(decrypted.fromEncrypted, isTrue);
    expect(decrypted.safeSummary.contains('secret123'), isFalse);
    expect(decrypted.safeSummary.contains('sub.example.com'), isTrue);
  });

  test('round-trips single config URI and rejects wrong password', () async {
    const cfg =
        'vless://11111111-1111-1111-1111-111111111111@nl.example.com:443?security=reality&pbk=abc&sid=01#NL%20Fast';
    final encrypted = await NoriCryptoLink.encrypt(
      content: cfg,
      password: 'right-password',
      iterations: 2000,
    );

    final decrypted = await NoriCryptoLink.decrypt(
      uri: encrypted,
      password: 'right-password',
      iterations: 2000,
    );
    expect(decrypted.kind, NoriLinkKind.config);
    expect(decrypted.content, cfg);
    expect(decrypted.safeSummary.contains('VLESS'), isTrue);

    await expectLater(
      () => NoriCryptoLink.decrypt(
        uri: encrypted,
        password: 'wrong-password',
        iterations: 2000,
      ),
      throwsA(isA<NoriCryptoException>()),
    );
  });

  test('parses nori:// deep links and detects direct single-config URIs', () {
    final enc = NoriCryptoLink.parseDeepLink('nori://crypt1/AAAA#MyLabel');
    expect(enc, isNotNull);
    expect(enc!.isEncrypted, isTrue);
    expect(enc.label, 'MyLabel');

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
