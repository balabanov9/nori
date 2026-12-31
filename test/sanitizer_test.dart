import 'package:flozvpn_app/models/floz_models.dart';
import 'package:flozvpn_app/services/error_reporter.dart';
import 'package:flozvpn_app/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ErrorSanitizer scrubbing', () {
    test('scrubs all proxy URI schemes', () {
      const sample =
          'fail vless://11111111-2222-3333-4444-555555555555@1.2.3.4:443?pbk=abc#DE '
          'and hy2://secretpass@example.com:8443/?sni=ya.ru '
          'and wireguard://privkey@5.6.7.8:51820 '
          'and nori://v1.abcdef1234567890';
      final cleaned = ErrorSanitizer.scrub(sample);
      expect(cleaned, isNot(contains('11111111-2222')));
      expect(cleaned, isNot(contains('secretpass')));
      expect(cleaned, isNot(contains('privkey')));
      expect(cleaned, isNot(contains('v1.abcdef')));
      expect(cleaned, contains('[КЛЮЧ СКРЫТ]'));
    });

    test('scrubs non-standard subscription URLs with opaque token paths', () {
      const sample =
          'Sync failed for https://flozsub.cloud/wT1Nj2q27MfBXnsd and '
          'https://cdn.example.net/u/a9f8e7d6c5b4a3f2 and '
          'https://alice:superpass@myvpn.org:8443/feed';
      final cleaned = ErrorSanitizer.scrub(sample);
      expect(cleaned, isNot(contains('wT1Nj2q27MfBXnsd')));
      expect(cleaned, isNot(contains('a9f8e7d6c5b4a3f2')));
      expect(cleaned, isNot(contains('superpass')));
      expect(cleaned, contains('[ССЫЛКА СКРЫТА]'));
    });

    test('preserves safe public URLs while scrubbing secret query params', () {
      const sample =
          'Check https://updates.edgegrid.online/latest.json and '
          'https://github.com/balabanov9/nori/issues/3 '
          'but hide ?pbk=RealPubKey123&sid=deadbeef&api_key=xyz999';
      final cleaned = ErrorSanitizer.scrub(sample);
      expect(cleaned, contains('https://updates.edgegrid.online/latest.json'));
      expect(cleaned, contains('https://github.com/balabanov9/nori/issues/3'));
      expect(cleaned, isNot(contains('RealPubKey123')));
      expect(cleaned, isNot(contains('deadbeef')));
      expect(cleaned, isNot(contains('xyz999')));
    });

    test('scrubs JWT, Bearer/Basic auth headers, bot tokens, and JSON secrets', () {
      const sample =
          'Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c '
          'bot 123456789:AAHfakeBotTokenValue1234567890abcdef '
          '{"password": "my-secret-pass", "pbk": "realityKey987", "hwid": "device-secret"}';
      final cleaned = ErrorSanitizer.scrub(sample);
      expect(cleaned, isNot(contains('eyJhbGci')));
      expect(cleaned, isNot(contains('AAHfakeBotToken')));
      expect(cleaned, isNot(contains('my-secret-pass')));
      expect(cleaned, isNot(contains('realityKey987')));
      expect(cleaned, isNot(contains('device-secret')));
    });
  });

  group('OTA SHA-256 mandatory validation', () {
    test('rejects missing, short, or non-hex SHA-256 manifests', () {
      for (final bad in ['', '1234', 'z' * 64, 'a' * 63, 'a' * 65]) {
        final m = UpdateManifest.fromJson({
          'version': '1.0.25',
          'versionCode': 26,
          'download_url': 'https://updates.edgegrid.online/dl/nori.apk',
          'sha256': bad,
        });
        expect(m.hasValidSha256, isFalse, reason: 'Expected invalid for "$bad"');
      }
    });

    test('accepts valid 64-hex SHA-256 (case-insensitive)', () {
      final m = UpdateManifest.fromJson({
        'version': '1.0.25',
        'versionCode': 26,
        'download_url': 'https://updates.edgegrid.online/dl/nori.apk',
        'sha256': 'A' * 64,
      });
      expect(m.hasValidSha256, isTrue);
      expect(m.sha256, 'a' * 64);
    });
  });

  group('Settings defaults and animation flags', () {
    test('includes max.ru in default direct domains and persists animation toggles', () {
      final s = FlozSettings();
      expect(s.bypassDomains, contains('max.ru'));
      expect(s.ambientEffects, isTrue);
      expect(s.seasonalSnow, isTrue);

      s.ambientEffects = false;
      s.seasonalSnow = false;
      final restored = FlozSettings.fromJson(s.toJson());
      expect(restored.ambientEffects, isFalse);
      expect(restored.seasonalSnow, isFalse);
      expect(restored.bypassDomains, contains('max.ru'));
    });
  });
}
