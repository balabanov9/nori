import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Separate non-synchronizing secrets for profile storage and recipient identity.
class DeviceVault {
  static const _vault = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  static final _pending = <String, Future<List<int>>>{};
  static Future<List<int>> secret(String purpose) => _pending.putIfAbsent(
    purpose,
    () => _read(purpose).whenComplete(() {
      _pending.remove(purpose);
    }),
  );

  static Future<List<int>> _read(String purpose) async {
    final key = 'nori.crypt2.$purpose';
    final stored = await _vault.read(key: key);
    if (stored != null) return base64Decode(stored);
    final bytes = await (await AesGcm.with256bits().newSecretKey())
        .extractBytes();
    final encoded = base64Encode(bytes);
    await _vault.write(key: key, value: encoded);
    if (await _vault.read(key: key) != encoded) {
      throw StateError('Не удалось сохранить ключ на устройстве');
    }
    return bytes;
  }

  static Future<String> seal(String value, String purpose) async {
    final key = SecretKey(await secret('storage'));
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(value),
      secretKey: key,
      aad: utf8.encode(purpose),
    );
    return base64Encode(box.concatenation());
  }

  static Future<String> open(String value, String purpose) async {
    final box = SecretBox.fromConcatenation(
      base64Decode(value),
      nonceLength: 12,
      macLength: 16,
    );
    final data = await AesGcm.with256bits().decrypt(
      box,
      secretKey: SecretKey(await secret('storage')),
      aad: utf8.encode(purpose),
    );
    return utf8.decode(data);
  }
}
