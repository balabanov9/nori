import 'dart:convert';

import 'device_vault.dart';

import 'package:cryptography/cryptography.dart';

import 'link_parser.dart';

/// Exception thrown when a `nori://crypt2/...` link cannot be parsed or decrypted.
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
    this.fromEncrypted = false,
  });

  final NoriLinkKind kind;
  final String content;
  final String? name;
  final bool fromEncrypted;

  String get dialogTitle => kind == NoriLinkKind.subscription
      ? 'Импортировать подписку?'
      : 'Импортировать конфиг?';

  /// Human-readable preview that never leaks secret paths, tokens, UUIDs, or passwords.
  String get safeSummary {
    if (fromEncrypted) {
      final label =
          name ??
          (kind == NoriLinkKind.subscription ? 'Подписка' : 'Личный конфиг');
      return '«$label»\nПараметры скрыты. Просмотр и экспорт отключены.\nДобавляйте профили только от знакомого отправителя.';
    }
    final lines = <String>[];
    final displayTitle = (name ?? '').trim().isNotEmpty ? name!.trim() : null;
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
    lines.add('Добавляйте только ссылки из проверенных источников.');
    return lines.join('\n');
  }
}

/// Result of parsing an incoming `nori://` URI before confirmation.
class NoriDeepLinkParsed {
  const NoriDeepLinkParsed.encrypted({required this.encryptedUri})
    : isEncrypted = true,
      directPayload = null;

  const NoriDeepLinkParsed.direct(this.directPayload)
    : isEncrypted = false,
      encryptedUri = null;

  final bool isEncrypted;
  final String? encryptedUri;
  final NoriDecryptedPayload? directPayload;
}

class NoriCryptoLink {
  static final RegExp _singleConfigPrefix = RegExp(
    r'^(?:vless|hy2|hysteria2|trojan|vmess|ss)://',
    caseSensitive: false,
  );

  static bool isNoriUri(String raw) =>
      raw.trim().toLowerCase().startsWith('nori://');

  static bool isEncryptedLink(String raw) {
    final t = raw.trim().toLowerCase();
    return t.startsWith('nori://crypt2/');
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

  /// Parses any incoming `nori://` deep link into either an encrypted reference
  /// (`nori://crypt2/...`) or a direct payload requiring user confirmation.
  static NoriDeepLinkParsed? parseDeepLink(String raw) {
    final trimmed = raw.trim();
    if (!isNoriUri(trimmed)) return null;

    if (isEncryptedLink(trimmed)) {
      return NoriDeepLinkParsed.encrypted(encryptedUri: trimmed);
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
        return NoriDeepLinkParsed.encrypted(encryptedUri: target);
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

  static const _prefix = 'nori://crypt2/';
  static const _releasePublic = 'SDRvYQltC+N1HwaSZnmRgOZPfx/8WP0T0I/8qb76FVU=';
  static const _releaseKey = String.fromEnvironment('NORI_CRYPT2_KEY');
  static final _exchange = X25519();
  static final _cipher = AesGcm.with256bits();
  static String _encode(List<int> value) =>
      base64UrlEncode(value).replaceAll('=', '');
  static List<int> _decode(String value) =>
      base64Url.decode(base64Url.normalize(value));

  static Future<String> deviceCode() async {
    final pair = await _exchange.newKeyPairFromSeed(
      await DeviceVault.secret('recipient'),
    );
    return 'N2-${_encode((await pair.extractPublicKey()).bytes)}';
  }

  static Future<SecretKey> _key(
    SimpleKeyPair pair,
    List<int> peer,
    List<int> header,
  ) async {
    final secret = await _exchange.sharedSecretKey(
      keyPair: pair,
      remotePublicKey: SimplePublicKey(peer, type: KeyPairType.x25519),
    );
    if ((await secret.extractBytes()).every((b) => b == 0)) {
      throw const NoriCryptoException('Неверный код устройства');
    }
    return Hkdf(
      hmac: Hmac.sha256(),
      outputLength: 32,
    ).deriveKey(secretKey: secret, nonce: header, info: utf8.encode(_prefix));
  }

  static Future<String> encrypt({
    required String content,
    String? name,
    String? recipient,
  }) async {
    final target = content.trim();
    if (!isSupportedImportTarget(target) ||
        target.length > 32000 ||
        (!isSubscriptionUrl(target) &&
            LinkParser.parseMany(target, group: 'Вручную').length != 1)) {
      throw const NoriCryptoException(
        'Введите адрес подписки или один ключ VPN',
      );
    }
    if ((name ?? '').length > 64 || (name ?? '').contains('\n')) {
      throw const NoriCryptoException(
        'Название должно занимать одну строку до 64 символов',
      );
    }
    final code = recipient?.trim() ?? '';
    if (recipient != null &&
        !RegExp(r'^N2-[A-Za-z0-9_-]{43}$').hasMatch(code)) {
      throw const NoriCryptoException('Вставьте код получателя N2-…');
    }
    final peer = recipient == null
        ? base64Decode(_releasePublic)
        : _decode(code.substring(3));
    final pair = await _exchange.newKeyPair();
    final header = [
      2,
      recipient == null ? 0 : 1,
      ...(await pair.extractPublicKey()).bytes,
    ];
    final key = await _key(pair, peer, header);
    final data = jsonEncode({'u': target, 'n': name?.trim() ?? ''});
    final box = await _cipher.encrypt(
      utf8.encode(data),
      secretKey: key,
      aad: header,
    );
    return _prefix + _encode([...header, ...box.concatenation()]);
  }

  static Future<NoriDecryptedPayload> decrypt({required String uri}) async {
    try {
      if (!isEncryptedLink(uri) || uri.length > 200000)
        throw const FormatException();
      final bytes = _decode(uri.trim().substring(_prefix.length));
      if (bytes.length < 63 || bytes[0] != 2 || bytes[1] > 1)
        throw const FormatException();
      if (bytes[1] == 0 && _releaseKey.isEmpty) {
        throw const NoriCryptoException(
          'Для этой ссылки требуется официальная сборка Nori',
        );
      }
      final seed = bytes[1] == 0
          ? base64Decode(_releaseKey)
          : await DeviceVault.secret('recipient');
      final header = bytes.sublist(0, 34);
      final key = await _key(
        await _exchange.newKeyPairFromSeed(seed),
        header.sublist(2),
        header,
      );
      final box = SecretBox.fromConcatenation(
        bytes.sublist(34),
        nonceLength: 12,
        macLength: 16,
      );
      final data = jsonDecode(
        utf8.decode(await _cipher.decrypt(box, secretKey: key, aad: header)),
      );
      final target = (data['u'] as String).trim();
      final name = (data['n'] as String).trim();
      if (!isSupportedImportTarget(target) ||
          name.length > 64 ||
          name.contains('\n'))
        throw const FormatException();
      return NoriDecryptedPayload(
        content: target,
        fromEncrypted: true,
        name: name.isEmpty ? null : name,
        kind: isSubscriptionUrl(target)
            ? NoriLinkKind.subscription
            : NoriLinkKind.config,
      );
    } on NoriCryptoException {
      rethrow;
    } catch (_) {
      throw const NoriCryptoException(
        'Ссылка повреждена или предназначена для другого устройства',
      );
    }
  }
}
