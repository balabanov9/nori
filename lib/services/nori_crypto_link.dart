import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import 'link_parser.dart';

/// Exception thrown when a `nori://crypt1/...` link cannot be parsed or decrypted.
class NoriCryptoException implements Exception {
  const NoriCryptoException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum NoriLinkKind { subscription, config }

/// Decrypted (or parsed) payload ready for user confirmation before import.
class NoriDecryptedPayload {
  const NoriDecryptedPayload({
    required this.kind,
    required this.content,
    this.name,
    this.label,
    this.fromEncrypted = false,
  });

  final NoriLinkKind kind;
  final String content;
  final String? name;
  final String? label;
  final bool fromEncrypted;

  String get dialogTitle => kind == NoriLinkKind.subscription
      ? 'Импортировать подписку?'
      : 'Импортировать конфиг?';

  /// Human-readable preview that never leaks secret paths, tokens, UUIDs, or passwords.
  String get safeSummary {
    final lines = <String>[];
    final displayTitle = (name ?? '').trim().isNotEmpty
        ? name!.trim()
        : ((label ?? '').trim().isNotEmpty ? label!.trim() : null);
    if (displayTitle != null) {
      lines.add('Название: $displayTitle');
    }
    if (kind == NoriLinkKind.subscription) {
      final uri = Uri.tryParse(content.trim());
      final host = (uri != null && uri.host.isNotEmpty)
          ? uri.host
          : 'внешний источник';
      lines.add('Источник: $host');
    } else {
      final parsed = LinkParser.parseMany(content, group: 'Вручную');
      if (parsed.length == 1) {
        final node = parsed.first;
        lines.add('Сервер: ${node.displayName}');
        lines.add(
          'Протокол: ${node.protocol.label} · ${node.maskedHost}:${node.port}',
        );
      } else if (parsed.isNotEmpty) {
        final protos = parsed.map((n) => n.protocol.label).toSet().join(', ');
        lines.add('Локаций: ${parsed.length} ($protos)');
      } else {
        lines.add('Одиночная конфигурация');
      }
    }
    if (fromEncrypted) {
      lines.add('Расшифровано локально (AES-256-GCM).');
    }
    lines.add('Добавляйте только ссылки из проверенных источников.');
    return lines.join('\n');
  }
}

/// Result of parsing an incoming `nori://` URI before password entry or confirmation.
class NoriDeepLinkParsed {
  const NoriDeepLinkParsed.encrypted({required this.encryptedUri, this.label})
    : isEncrypted = true,
      directPayload = null;

  const NoriDeepLinkParsed.direct(this.directPayload)
    : isEncrypted = false,
      encryptedUri = null,
      label = null;

  final bool isEncrypted;
  final String? encryptedUri;
  final String? label;
  final NoriDecryptedPayload? directPayload;
}

class _CryptRequest {
  const _CryptRequest({
    required this.password,
    required this.salt,
    required this.nonce,
    required this.iterations,
    required this.data,
    required this.aad,
    this.mac,
  });

  final String password;
  final Uint8List salt;
  final Uint8List nonce;
  final int iterations;
  final Uint8List data;
  final Uint8List aad;
  final Uint8List? mac;
}

class _EncryptOutput {
  const _EncryptOutput(this.cipherText, this.mac);

  final Uint8List cipherText;
  final Uint8List mac;
}

Future<_EncryptOutput> _runEncrypt(_CryptRequest req) async {
  final pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: req.iterations,
    bits: 256,
  );
  final key = await pbkdf2.deriveKeyFromPassword(
    password: req.password,
    nonce: req.salt,
  );
  final aes = AesGcm.with256bits();
  final box = await aes.encrypt(
    req.data,
    secretKey: key,
    nonce: req.nonce,
    aad: req.aad,
  );
  return _EncryptOutput(
    Uint8List.fromList(box.cipherText),
    Uint8List.fromList(box.mac.bytes),
  );
}

Future<Uint8List> _runDecrypt(_CryptRequest req) async {
  final pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: req.iterations,
    bits: 256,
  );
  final key = await pbkdf2.deriveKeyFromPassword(
    password: req.password,
    nonce: req.salt,
  );
  final aes = AesGcm.with256bits();
  final box = SecretBox(req.data, nonce: req.nonce, mac: Mac(req.mac!));
  final plain = await aes.decrypt(box, secretKey: key, aad: req.aad);
  return Uint8List.fromList(plain);
}

/// Wire-compatible encoder/decoder for `nori://crypt1/...` links and `nori://` deep links.
///
/// Binary blob format (Base64URL without padding):
/// `[version:1 (0x01)] [salt:16] [nonce:12] [ciphertext:N] [gcm_tag:16]`
/// - KDF: PBKDF2-HMAC-SHA256, 200 000 iterations, 256-bit key
/// - Cipher: AES-256-GCM
/// - AAD: `utf8("nori:crypt1:") || version || salt || nonce`
class NoriCryptoLink {
  static const String scheme = 'nori';
  static const String cryptHost = 'crypt1';
  static const int version = 1;
  static const int pbkdf2Iterations = 200000;
  static const int saltLength = 16;
  static const int nonceLength = 12;
  static const int macLength = 16;
  static const String aadPrefix = 'nori:crypt1:';

  static final RegExp _singleConfigPrefix = RegExp(
    r'^(?:vless|hy2|hysteria2|trojan|vmess|ss)://',
    caseSensitive: false,
  );

  static bool isNoriUri(String raw) =>
      raw.trim().toLowerCase().startsWith('nori://');

  static bool isEncryptedLink(String raw) {
    final t = raw.trim().toLowerCase();
    return t.startsWith('nori://crypt1/') || t.startsWith('nori://crypt1?');
  }

  static bool isSubscriptionUrl(String raw) {
    final t = raw.trim().toLowerCase();
    final uri = Uri.tryParse(t);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        !RegExp(r'\s').hasMatch(t);
  }

  static bool isSingleConfigLine(String line) =>
      _singleConfigPrefix.hasMatch(line.trim());

  /// True when [raw] contains one or more single-node config URIs
  /// (`vless://`, `hy2://`, `hysteria2://`, `trojan://`, `vmess://`, `ss://`).
  static bool isDirectConfigInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    if (lines.isEmpty) return false;
    return lines.every(isSingleConfigLine);
  }

  static bool isSupportedImportTarget(String raw) =>
      isSubscriptionUrl(raw) || isDirectConfigInput(raw);

  static Uint8List _buildAad(int ver, Uint8List salt, Uint8List nonce) {
    final prefix = utf8.encode(aadPrefix);
    final out = Uint8List(prefix.length + 1 + salt.length + nonce.length);
    out.setRange(0, prefix.length, prefix);
    out[prefix.length] = ver;
    out.setRange(prefix.length + 1, prefix.length + 1 + salt.length, salt);
    out.setRange(prefix.length + 1 + salt.length, out.length, nonce);
    return out;
  }

  static Uint8List _randomBytes(int length) {
    final rng = Random.secure();
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = rng.nextInt(256);
    }
    return out;
  }

  static Uint8List _decodeBase64UrlLoose(String input) {
    final clean = input
        .trim()
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAll('+', '-')
        .replaceAll('/', '_');
    if (clean.isEmpty) {
      throw const NoriCryptoException('Пустые данные в крипто-ссылке');
    }
    final rem = clean.length % 4;
    if (rem == 1) {
      throw const NoriCryptoException('Повреждённая крипто-ссылка');
    }
    final padded = rem == 0 ? clean : clean + ('=' * (4 - rem));
    try {
      return Uint8List.fromList(base64Url.decode(padded));
    } catch (_) {
      throw const NoriCryptoException('Повреждённая кодировка крипто-ссылки');
    }
  }

  /// Extracts optional unencrypted `#label` fragment from a `nori://crypt1/...` URI.
  static String? extractLabel(String raw) {
    final t = raw.trim();
    final hashIdx = t.indexOf('#');
    if (hashIdx == -1 || hashIdx + 1 >= t.length) return null;
    try {
      final decoded = Uri.decodeComponent(t.substring(hashIdx + 1)).trim();
      return decoded.isEmpty ? null : decoded;
    } catch (_) {
      final rawFrag = t.substring(hashIdx + 1).trim();
      return rawFrag.isEmpty ? null : rawFrag;
    }
  }

  /// Parses any incoming `nori://` deep link into either an encrypted reference
  /// (`nori://crypt1/...`) or a direct payload requiring user confirmation.
  static NoriDeepLinkParsed? parseDeepLink(String raw) {
    final trimmed = raw.trim();
    if (!isNoriUri(trimmed)) return null;

    if (isEncryptedLink(trimmed)) {
      return NoriDeepLinkParsed.encrypted(
        encryptedUri: trimmed,
        label: extractLabel(trimmed),
      );
    }

    // Convenience pass-through: nori://https://... or nori://vless://...
    final afterScheme = trimmed.substring(7); // strip 'nori://'
    if (isSubscriptionUrl(afterScheme)) {
      return NoriDeepLinkParsed.direct(
        NoriDecryptedPayload(
          kind: NoriLinkKind.subscription,
          content: afterScheme,
        ),
      );
    }
    if (isDirectConfigInput(afterScheme)) {
      return NoriDeepLinkParsed.direct(
        NoriDecryptedPayload(kind: NoriLinkKind.config, content: afterScheme),
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;

    final host = uri.host.toLowerCase();
    if (host == 'import' ||
        host == 'sub' ||
        host == 'add' ||
        host == 'install-config' ||
        host == 'open') {
      final target =
          (uri.queryParameters['url'] ??
                  uri.queryParameters['link'] ??
                  uri.queryParameters['config'] ??
                  '')
              .trim();
      final name =
          (uri.queryParameters['name'] ?? uri.queryParameters['title'] ?? '')
              .trim();
      if (target.isEmpty) return null;

      if (isEncryptedLink(target)) {
        return NoriDeepLinkParsed.encrypted(
          encryptedUri: target,
          label: name.isNotEmpty ? name : extractLabel(target),
        );
      }
      if (isSubscriptionUrl(target)) {
        return NoriDeepLinkParsed.direct(
          NoriDecryptedPayload(
            kind: NoriLinkKind.subscription,
            content: target,
            name: name.isEmpty ? null : name,
          ),
        );
      }
      if (isDirectConfigInput(target)) {
        return NoriDeepLinkParsed.direct(
          NoriDecryptedPayload(
            kind: NoriLinkKind.config,
            content: target,
            name: name.isEmpty ? null : name,
          ),
        );
      }
    }
    return null;
  }

  /// Encrypts a subscription URL or single config URI(s) into `nori://crypt1/<b64url>`.
  static Future<String> encrypt({
    required String content,
    required String password,
    String? name,
    String? label,
    int iterations = pbkdf2Iterations,
  }) async {
    final cleanContent = content.trim();
    if (cleanContent.isEmpty) {
      throw const NoriCryptoException('Введите ссылку подписки или конфиг');
    }
    if (!isSupportedImportTarget(cleanContent)) {
      throw const NoriCryptoException(
        'Поддерживаются ссылки https:// и конфиги vless://, hy2://, trojan://, vmess://, ss://',
      );
    }
    if (password.isEmpty) {
      throw const NoriCryptoException('Введите пароль шифрования');
    }

    final isSub = isSubscriptionUrl(cleanContent);
    final cleanName = (name ?? '').trim();
    final payloadMap = <String, dynamic>{
      'v': version,
      't': isSub ? 'sub' : 'cfg',
      'u': cleanContent,
      if (cleanName.isNotEmpty) 'n': cleanName,
    };
    final plainBytes = Uint8List.fromList(utf8.encode(jsonEncode(payloadMap)));

    final salt = _randomBytes(saltLength);
    final nonce = _randomBytes(nonceLength);
    final aad = _buildAad(version, salt, nonce);
    final req = _CryptRequest(
      password: password,
      salt: salt,
      nonce: nonce,
      iterations: iterations,
      data: plainBytes,
      aad: aad,
    );

    final out = kIsWeb
        ? await _runEncrypt(req)
        : await Isolate.run(() => _runEncrypt(req));

    final blob = Uint8List(
      1 + saltLength + nonceLength + out.cipherText.length + macLength,
    );
    var offset = 0;
    blob[offset++] = version;
    blob.setRange(offset, offset + saltLength, salt);
    offset += saltLength;
    blob.setRange(offset, offset + nonceLength, nonce);
    offset += nonceLength;
    blob.setRange(offset, offset + out.cipherText.length, out.cipherText);
    offset += out.cipherText.length;
    blob.setRange(offset, offset + macLength, out.mac);

    final encoded = base64UrlEncode(blob).replaceAll('=', '');
    final cleanLabel = (label ?? '').trim();
    if (cleanLabel.isNotEmpty) {
      return '$scheme://$cryptHost/$encoded#${Uri.encodeComponent(cleanLabel)}';
    }
    return '$scheme://$cryptHost/$encoded';
  }

  /// Decrypts a `nori://crypt1/...` URI using [password].
  static Future<NoriDecryptedPayload> decrypt({
    required String uri,
    required String password,
    int iterations = pbkdf2Iterations,
  }) async {
    final trimmed = uri.trim();
    if (!isEncryptedLink(trimmed)) {
      throw const NoriCryptoException(
        'Ссылка должна начинаться с nori://crypt1/',
      );
    }
    if (password.isEmpty) {
      throw const NoriCryptoException('Введите пароль');
    }

    final label = extractLabel(trimmed);
    var body = trimmed;
    final hashIdx = body.indexOf('#');
    if (hashIdx != -1) {
      body = body.substring(0, hashIdx);
    }

    String token;
    final lower = body.toLowerCase();
    if (lower.startsWith('nori://crypt1/')) {
      token = body.substring('nori://crypt1/'.length);
      final qIdx = token.indexOf('?');
      if (qIdx != -1) token = token.substring(0, qIdx);
    } else {
      final parsed = Uri.tryParse(body);
      token =
          (parsed?.queryParameters['d'] ??
                  parsed?.queryParameters['data'] ??
                  '')
              .trim();
    }

    final blob = _decodeBase64UrlLoose(token);
    const minLen = 1 + saltLength + nonceLength + macLength + 1;
    if (blob.length < minLen) {
      throw const NoriCryptoException('Крипто-ссылка повреждена или обрезана');
    }
    final ver = blob[0];
    if (ver != version) {
      throw NoriCryptoException(
        'Неподдерживаемая версия крипто-ссылки (v$ver)',
      );
    }

    final salt = Uint8List.sublistView(blob, 1, 1 + saltLength);
    final nonce = Uint8List.sublistView(
      blob,
      1 + saltLength,
      1 + saltLength + nonceLength,
    );
    final cipherText = Uint8List.sublistView(
      blob,
      1 + saltLength + nonceLength,
      blob.length - macLength,
    );
    final mac = Uint8List.sublistView(blob, blob.length - macLength);
    final aad = _buildAad(ver, salt, nonce);

    final req = _CryptRequest(
      password: password,
      salt: Uint8List.fromList(salt),
      nonce: Uint8List.fromList(nonce),
      iterations: iterations,
      data: Uint8List.fromList(cipherText),
      aad: aad,
      mac: Uint8List.fromList(mac),
    );

    Uint8List plainBytes;
    try {
      plainBytes = kIsWeb
          ? await _runDecrypt(req)
          : await Isolate.run(() => _runDecrypt(req));
    } on SecretBoxAuthenticationError {
      throw const NoriCryptoException(
        'Неверный пароль или повреждённая ссылка',
      );
    } catch (e) {
      if (e is NoriCryptoException) rethrow;
      throw const NoriCryptoException(
        'Неверный пароль или повреждённая ссылка',
      );
    }

    final plainText = utf8.decode(plainBytes, allowMalformed: false).trim();
    if (plainText.isEmpty) {
      throw const NoriCryptoException('Расшифрованная ссылка пуста');
    }

    String content = plainText;
    String? name;

    if (plainText.startsWith('{')) {
      try {
        final decoded = jsonDecode(plainText);
        if (decoded is Map<String, dynamic> && decoded['u'] is String) {
          content = (decoded['u'] as String).trim();
          final rawName = decoded['n'];
          if (rawName is String && rawName.trim().isNotEmpty) {
            name = rawName.trim();
          }
        }
      } catch (_) {
        // Fall through to raw check
      }
    }

    if (content.isEmpty) {
      throw const NoriCryptoException('Содержимое крипто-ссылки пусто');
    }

    final NoriLinkKind kind;
    if (isSubscriptionUrl(content)) {
      kind = NoriLinkKind.subscription;
    } else if (isDirectConfigInput(content)) {
      kind = NoriLinkKind.config;
    } else {
      throw const NoriCryptoException(
        'Внутри ссылки не найдены подписка https:// или конфиг VPN',
      );
    }

    return NoriDecryptedPayload(
      kind: kind,
      content: content,
      name: name,
      label: label,
      fromEncrypted: true,
    );
  }
}
