import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_status_bridge.dart';
import 'smart_http_stub.dart'
    if (dart.library.io) 'smart_http_io.dart' as smart_http;

/// Single source of truth for app version & company info across UI and crash reports.
class FlozAppInfo {
  static const String appName = 'Nori';
  static const String version = '1.0.25';
  static const int buildNumber = 26;
  static const String coreVersion = 'Xray 26.12.22';
  static const String companyName = 'Nori Contributors';
  static const String companyNumber = 'MIT';
  static const String companyJurisdiction = 'Open-Source';
  static const String incorporatedDate = '2026';
  static const String githubUrl = 'https://github.com/balabanov9/nori';
  static const String docsUrl = 'https://github.com/balabanov9/nori#readme';
  static const String copyright = 'Nori · v1.0.0 · MIT License';
}

/// Automatically scrubs VPN keys, subscription URLs, tokens, and UUIDs before
/// displaying, copying, or sending any error report.
class ErrorSanitizer {
  static const Set<String> _publicSafeHosts = {
    'github.com',
    'api.github.com',
    'updates.edgegrid.online',
    'crash.edgegrid.online',
    'nori.edgegrid.online',
    'cp.cloudflare.com',
    'www.gstatic.com',
  };

  static final RegExp _proxyUriRe = RegExp(
    r'\b(?:nori|vless|vmess|trojan|ss|ssr|hy2|hysteria2|tuic|wireguard|wg|socks5?|anytls|naive\+https)://[^\s"\x27<>]+',
    caseSensitive: false,
  );
  static final RegExp _credUrlRe = RegExp(
    r'https?://[^/\s:@]+:[^@\s]+@[^\s"\x27<>]+',
    caseSensitive: false,
  );
  static final RegExp _uuidRe = RegExp(
    r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b',
    caseSensitive: false,
  );
  static final RegExp _jwtRe = RegExp(
    r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b',
  );
  static final RegExp _botTokenRe = RegExp(
    r'\b\d{8,12}:[A-Za-z0-9_-]{30,}\b',
  );
  static final RegExp _keywordUrlRe = RegExp(
    r'https?://[^\s"\x27<>]*(?:sub|token|auth|key|pass|secret|uuid|profile|link|hwid)[^\s"\x27<>]*',
    caseSensitive: false,
  );
  static final RegExp _opaqueSubUrlRe = RegExp(
    r'https?://[^\s"\x27<>]+',
    caseSensitive: false,
  );
  static final RegExp _opaqueSegmentRe = RegExp(
    r'^(?=(?:.*[A-Za-z]))(?=(?:.*\d))[A-Za-z0-9_-]{12,}$|^[0-9a-fA-F]{16,}$',
  );
  static final RegExp _querySecretRe = RegExp(
    r'([?&](?:pbk|sid|password|pass|token|secret|auth|spx|key|access_token|api_key|hwid|id)=)[^&\s"\x27<>]+',
    caseSensitive: false,
  );
  static final RegExp _authHeaderRe = RegExp(
    r'(Authorization:\s*(?:Bearer|Basic|Token)\s+)[^\s"\x27<>]+',
    caseSensitive: false,
  );
  static final RegExp _jsonSecretRe = RegExp(
    r'("(?:password|pass|token|secret|privateKey|publicKey|pbk|sid|auth|apiKey|api_key|hwid)"\s*:\s*")[^"]+(")',
    caseSensitive: false,
  );

  static bool _looksLikeOpaqueSubscriptionUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    if (_publicSafeHosts.contains(host)) return false;
    if (uri.userInfo.isNotEmpty) return true;
    for (final seg in uri.pathSegments) {
      if (_opaqueSegmentRe.hasMatch(seg)) return true;
    }
    return false;
  }

  static String scrub(String input, {int maxLength = 4000}) {
    var out = input;
    if (out.length > maxLength) {
      out = '${out.substring(0, maxLength)}\n...[обрезано]';
    }
    out = out.replaceAll(_proxyUriRe, '[КЛЮЧ СКРЫТ]');
    out = out.replaceAll(_credUrlRe, '[ССЫЛКА СКРЫТА]');
    out = out.replaceAll(_jwtRe, '[JWT СКРЫТ]');
    out = out.replaceAll(_botTokenRe, '[ТОКЕН СКРЫТ]');
    out = out.replaceAll(_uuidRe, '[UUID]');
    out = out.replaceAll(_keywordUrlRe, '[ССЫЛКА СКРЫТА]');
    out = out.replaceAllMapped(_opaqueSubUrlRe, (m) {
      final url = m.group(0)!;
      return _looksLikeOpaqueSubscriptionUrl(url) ? '[ССЫЛКА СКРЫТА]' : url;
    });
    out = out.replaceAllMapped(_querySecretRe, (m) => '${m.group(1)}[СКРЫТО]');
    out = out.replaceAllMapped(_authHeaderRe, (m) => '${m.group(1)}[СКРЫТО]');
    out = out.replaceAllMapped(_jsonSecretRe, (m) => '${m.group(1)}[СКРЫТО]${m.group(2)}');
    return out.trim();
  }
}

class ErrorReportDraft {
  ErrorReportDraft({
    required this.source,
    required this.title,
    required String message,
    String stackTrace = '',
    this.userComment = '',
    this.appVersion = FlozAppInfo.version,
    Map<String, String>? deviceInfo,
    Map<String, String>? appContext,
    DateTime? createdAt,
  })  : message = ErrorSanitizer.scrub(message, maxLength: 3500),
        stackTrace = ErrorSanitizer.scrub(stackTrace, maxLength: 10000),
        deviceInfo = Map<String, String>.from(deviceInfo ?? const {}),
        appContext = Map<String, String>.from(appContext ?? const {}),
        createdAt = createdAt ?? DateTime.now();

  final String source;
  final String title;
  final String message;
  final String stackTrace;
  final String appVersion;
  final Map<String, String> deviceInfo;
  final Map<String, String> appContext;
  final DateTime createdAt;
  String userComment;

  String get sourceLabel {
    switch (source.toLowerCase()) {
      case 'xray':
        return 'ЯДРО XRAY';
      case 'subscription':
        return 'ПОДПИСКА';
      case 'network':
        return 'СЕТЬ';
      case 'test':
        return 'ТЕСТОВЫЙ ОТЧЁТ';
      case 'flutter':
      case 'dart':
        return 'СБОЙ ПРИЛОЖЕНИЯ';
      default:
        return source.toUpperCase();
    }
  }

  String get deviceSummary {
    final maker = deviceInfo['manufacturer'] ?? '';
    final model = deviceInfo['model'] ?? '';
    if (model.isNotEmpty) {
      if (maker.isNotEmpty && !model.toLowerCase().startsWith(maker.toLowerCase())) {
        return '$maker $model';
      }
      return model;
    }
    return deviceInfo['platform'] ?? 'Неизвестно';
  }

  String get osSummary {
    final os = deviceInfo['osVersion'] ?? deviceInfo['platform'] ?? 'Неизвестно';
    final sdk = deviceInfo['sdkInt'];
    if (sdk != null && sdk.isNotEmpty) return '$os · API $sdk';
    return os;
  }

  Map<String, dynamic> toJson() => {
        'appVersion': appVersion,
        'source': source,
        'title': ErrorSanitizer.scrub(title, maxLength: 160),
        'message': ErrorSanitizer.scrub(message, maxLength: 3500),
        'stackTrace': ErrorSanitizer.scrub(stackTrace, maxLength: 10000),
        'userComment': ErrorSanitizer.scrub(userComment, maxLength: 800),
        'device': deviceInfo.map(
          (k, v) => MapEntry(k, ErrorSanitizer.scrub(v, maxLength: 200)),
        ),
        'context': appContext.map(
          (k, v) => MapEntry(k, ErrorSanitizer.scrub(v, maxLength: 200)),
        ),
        'clientTimestamp': createdAt.toIso8601String(),
      };

  String toPlainText() {
    final b = StringBuffer()
      ..writeln('Nori $appVersion · Отчёт об ошибке [$source]')
      ..writeln('Время: ${createdAt.toIso8601String()}')
      ..writeln('Заголовок: $title')
      ..writeln('Ошибка: $message');
    if (userComment.trim().isNotEmpty) {
      b.writeln('Комментарий: ${ErrorSanitizer.scrub(userComment, maxLength: 800)}');
    }
    if (deviceInfo.isNotEmpty) {
      b.writeln('\nУстройство:');
      deviceInfo.forEach((k, v) {
        if (v.isNotEmpty) b.writeln('  $k: $v');
      });
    }
    if (appContext.isNotEmpty) {
      b.writeln('\nКонтекст:');
      appContext.forEach((k, v) {
        if (v.isNotEmpty) b.writeln('  $k: $v');
      });
    }
    if (stackTrace.trim().isNotEmpty) {
      b.writeln('\nСтек-трейс:\n$stackTrace');
    }
    return b.toString();
  }

  /// Realistic sample for hidden Developer Mode / Web preview (`?preview=error`).
  factory ErrorReportDraft.previewSample({
    Map<String, String>? deviceInfo,
    Map<String, String>? appContext,
  }) =>
      ErrorReportDraft(
        source: 'test',
        title: 'Не удалось запустить туннель Xray',
        message:
            'Тестовое событие: порт 10808 временно занят другим процессом. '
            'Ключ vless://demo-secret-key@example.com:443?pbk=hidden автоматически скрыт.',
        stackTrace:
            '#0 NoriVpnCore.startXray (TunnelService.kt:142)\n'
            '#1 NativeStatusBridge.startVpn (native_status_bridge.dart:41)\n'
            '#2 FlozController.toggleConnect (floz_controller.dart:368)',
        deviceInfo: deviceInfo ??
            {
              'platform': kIsWeb ? 'Web' : 'Android',
              'manufacturer': kIsWeb ? 'Browser' : 'vivo',
              'model': kIsWeb ? 'Веб-превью' : 'iQOO Z10',
              'osVersion': kIsWeb ? 'Веб-интерфейс' : 'Android 15',
              'sdkInt': kIsWeb ? '' : '35',
              'abis': kIsWeb ? 'web' : 'arm64-v8a',
            },
        appContext: appContext ??
            {
              'status': 'disconnected',
              'country': 'FI',
              'protocol': 'vless',
              'mode': 'rule',
            },
      );
}

class ErrorSendResult {
  const ErrorSendResult({
    required this.ok,
    required this.offlineQueued,
    required this.statusMessage,
    this.reportId,
  });

  final bool ok;
  final bool offlineQueued;
  final String statusMessage;
  final String? reportId;
}

class ErrorReportService extends ChangeNotifier {
  ErrorReportService._();

  static final ErrorReportService instance = ErrorReportService._();

  static const String defaultEndpoint = 'https://crash.edgegrid.online/api/reports';
  static const String _prefEndpoint = 'floz_err_endpoint';
  static const String _prefPromptEnabled = 'floz_err_prompt';
  static const String _prefDevMode = 'floz_dev_mode';
  static const String _prefQueue = 'floz_err_queue';
  static const int _maxQueue = 20;

  String endpoint = defaultEndpoint;
  int httpProxyPort = 10809;
  bool promptEnabled = true;
  bool devModeEnabled = false;
  bool isModalOpen = false;
  int queuedCount = 0;

  bool _initialized = false;
  bool _isSendingInternal = false;
  DateTime? _lastShownAt;
  String? _lastDedupKey;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_prefEndpoint);
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        endpoint = savedUrl.trim();
      }
      promptEnabled = prefs.getBool(_prefPromptEnabled) ?? true;
      devModeEnabled = prefs.getBool(_prefDevMode) ?? false;
      queuedCount = (prefs.getStringList(_prefQueue) ?? const []).length;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setDevModeEnabled(bool enabled) async {
    devModeEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDevMode, enabled);
    } catch (_) {}
  }

  Future<void> setPromptEnabled(bool enabled) async {
    promptEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefPromptEnabled, enabled);
    } catch (_) {}
  }

  Future<void> setEndpoint(String url) async {
    final trimmed = url.trim();
    endpoint = trimmed.isEmpty ? defaultEndpoint : trimmed;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefEndpoint, endpoint);
    } catch (_) {}
  }

  bool canShowFor(String source, String message, {bool force = false}) {
    if (_isSendingInternal) return false;
    if (isModalOpen) return false;
    if (!force && !promptEnabled) return false;
    if (force) return true;
    final key = '$source|${message.substring(0, message.length > 80 ? 80 : message.length)}';
    final now = DateTime.now();
    if (_lastDedupKey == key &&
        _lastShownAt != null &&
        now.difference(_lastShownAt!) < const Duration(seconds: 6)) {
      return false;
    }
    _lastDedupKey = key;
    _lastShownAt = now;
    return true;
  }

  Future<Map<String, String>> collectDeviceInfo({
    String? screenSize,
    String? pixelRatio,
  }) async {
    final info = <String, String>{};
    if (NativeStatusBridge.isSupported) {
      info.addAll(await NativeStatusBridge.getDeviceInfo());
    } else if (kIsWeb) {
      info['platform'] = 'Web';
      info['manufacturer'] = 'Browser';
      info['model'] = defaultTargetPlatform.name;
      info['osVersion'] = 'Web';
      info['abis'] = 'web';
      final host = Uri.base.host;
      if (host.isNotEmpty) info['host'] = host;
    } else {
      info['platform'] = defaultTargetPlatform.name;
      info['osVersion'] = defaultTargetPlatform.name;
      info['model'] = 'Desktop';
    }
    if (screenSize != null && screenSize.isNotEmpty) {
      info['screen'] = screenSize;
    }
    if (pixelRatio != null && pixelRatio.isNotEmpty) {
      info['dpr'] = pixelRatio;
    }
    return info;
  }

  Future<ErrorSendResult> sendReport(
    ErrorReportDraft draft, {
    int? httpProxyPort,
  }) async {
    final proxyPort = httpProxyPort ?? this.httpProxyPort;
    _isSendingInternal = true;
    final payloadJson = jsonEncode(draft.toJson());
    try {
      final uri = Uri.tryParse(endpoint.trim());
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        await _enqueue(payloadJson);
        return const ErrorSendResult(
          ok: false,
          offlineQueued: true,
          statusMessage: 'Некорректный адрес сервера — сохранено на устройстве',
        );
      }
      final res = await smart_http.smartPostResponseImpl(
        uri,
        headers: const {
          'Content-Type': 'application/json; charset=utf-8',
          'X-Nori-Client': 'nori/${FlozAppInfo.version}',
        },
        body: payloadJson,
        timeout: const Duration(seconds: 10),
        httpProxyPort: proxyPort,
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        String? rid;
        try {
          final map = jsonDecode(res.body) as Map<String, dynamic>;
          rid = map['id']?.toString();
        } catch (_) {}
        return ErrorSendResult(
          ok: true,
          offlineQueued: false,
          reportId: rid,
          statusMessage: 'Отправлено разработчику',
        );
      }
      await _enqueue(payloadJson);
      return ErrorSendResult(
        ok: false,
        offlineQueued: true,
        statusMessage: 'Сервер ответил ${res.statusCode} — сохранено локально',
      );
    } catch (_) {
      await _enqueue(payloadJson);
      return const ErrorSendResult(
        ok: false,
        offlineQueued: true,
        statusMessage: 'Нет связи с сервером — отчёт сохранён на телефоне',
      );
    } finally {
      _isSendingInternal = false;
    }
  }

  Future<void> _enqueue(String jsonPayload) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = List<String>.from(prefs.getStringList(_prefQueue) ?? const []);
      list.add(jsonPayload);
      while (list.length > _maxQueue) {
        list.removeAt(0);
      }
      await prefs.setStringList(_prefQueue, list);
      queuedCount = list.length;
      notifyListeners();
    } catch (_) {}
  }

  /// Silently tries sending locally queued offline reports without popping dialogs.
  Future<int> flushQueue({int? httpProxyPort}) async {
    if (_isSendingInternal) return 0;
    final proxyPort = httpProxyPort ?? this.httpProxyPort;
    _isSendingInternal = true;
    var sent = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = List<String>.from(prefs.getStringList(_prefQueue) ?? const []);
      if (list.isEmpty) {
        queuedCount = 0;
        return 0;
      }
      final uri = Uri.tryParse(endpoint.trim());
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        return 0;
      }
      final remaining = <String>[];
      for (final item in list) {
        try {
          final res = await smart_http.smartPostResponseImpl(
            uri,
            headers: const {
              'Content-Type': 'application/json; charset=utf-8',
              'X-Nori-Client': 'nori/${FlozAppInfo.version}',
            },
            body: item,
            timeout: const Duration(seconds: 8),
            httpProxyPort: proxyPort,
          );
          if (res.statusCode >= 200 && res.statusCode < 300) {
            sent++;
          } else {
            remaining.add(item);
          }
        } catch (_) {
          remaining.add(item);
        }
      }
      await prefs.setStringList(_prefQueue, remaining);
      queuedCount = remaining.length;
      notifyListeners();
    } catch (_) {
    } finally {
      _isSendingInternal = false;
    }
    return sent;
  }
}
