import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'apk_downloader_stub.dart'
    if (dart.library.io) 'apk_downloader_io.dart' as downloader;
import 'error_reporter.dart';
import 'smart_http_stub.dart'
    if (dart.library.io) 'smart_http_io.dart' as smart_http;

class UpdateNoteItem {
  const UpdateNoteItem({
    required this.icon,
    required this.title,
    required this.description,
  });

  /// Icon key returned by API: speed | island | smooth | security | network | fix
  final String icon;
  final String title;
  final String description;

  factory UpdateNoteItem.fromJson(Map<String, dynamic> json) => UpdateNoteItem(
        icon: (json['icon'] ?? 'smooth').toString().toLowerCase(),
        title: (json['title'] ?? '').toString(),
        description: (json['description'] ?? json['desc'] ?? '').toString(),
      );
}

class UpdateManifest {
  const UpdateManifest({
    required this.enabled,
    required this.version,
    required this.versionCode,
    required this.sizeLabel,
    required this.sizeBytes,
    required this.title,
    required this.downloadUrl,
    required this.sha256,
    required this.mandatory,
    required this.notes,
  });

  final bool enabled;
  final String version;
  final int versionCode;
  final String sizeLabel;
  final int sizeBytes;
  final String title;
  final String downloadUrl;
  final String sha256;
  final bool mandatory;
  final List<UpdateNoteItem> notes;

  static final RegExp _sha256Re = RegExp(r'^[0-9a-f]{64}$');

  bool get hasValidSha256 => _sha256Re.hasMatch(sha256);

  bool isNewerThan(int currentBuildNumber) =>
      enabled && versionCode > currentBuildNumber;

  factory UpdateManifest.fromJson(Map<String, dynamic> json) {
    final rawNotes = json['notes'] as List<dynamic>? ?? const [];
    final parsedCode = (json['versionCode'] as num?)?.toInt() ?? 0;
    return UpdateManifest(
      enabled: json['enabled'] as bool? ?? true,
      version: (json['version'] ?? FlozAppInfo.version).toString(),
      versionCode: parsedCode,
      sizeLabel: (json['size'] ?? json['size_label'] ?? '').toString(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? 'Доступно обновление').toString(),
      downloadUrl: (json['download_url'] ?? json['url'] ?? '').toString(),
      sha256: (json['sha256'] ?? '').toString().trim().toLowerCase(),
      mandatory: json['mandatory'] as bool? ?? false,
      notes: rawNotes
          .whereType<Map<String, dynamic>>()
          .map(UpdateNoteItem.fromJson)
          .where((n) => n.title.isNotEmpty)
          .toList(),
    );
  }

  /// Sample matching the exact API JSON contract (used ONLY inside hidden Dev Menu or `?preview=update`).
  factory UpdateManifest.previewSample() => const UpdateManifest(
        enabled: true,
        version: '1.0.13',
        versionCode: 14,
        sizeLabel: '24.9 МБ',
        sizeBytes: 24900000,
        title: 'Доступно обновление',
        downloadUrl: '',
        sha256: '',
        mandatory: false,
        notes: [
          UpdateNoteItem(
            icon: 'network',
            title: 'Hysteria2 и обновления при VPN',
            description: 'Нативный outbound Xray v26 и загрузка обновлений через локальный прокси',
          ),
          UpdateNoteItem(
            icon: 'security',
            title: 'Удаление подписок и квота',
            description: 'Удаление с подтверждением и честный статус квоты или безлимита',
          ),
          UpdateNoteItem(
            icon: 'speed',
            title: 'Чистые настройки и правила',
            description: 'Убран лишний тумблер острова, нормализация доменов и реальный режим TUN',
          ),
        ],
      );
}

enum UpdateCheckOutcome { updateAvailable, upToDate, failed }

class UpdateCheckResult {
  const UpdateCheckResult({required this.outcome, this.manifest});

  final UpdateCheckOutcome outcome;
  final UpdateManifest? manifest;
}

/// Fetches update metadata from the self-hosted Cloudflare Tunnel OTA server.
/// Automatically routes through local Xray proxy when VPN is active.
class UpdateService {
  static const String defaultEndpoint = 'https://updates.edgegrid.online/nori/latest';
  static const bool autoCheckOnLaunch = true;

  static Future<UpdateManifest?> fetch([String apiUrl = defaultEndpoint]) async {
    final uri = Uri.tryParse(apiUrl.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    String? body;
    if (kIsWeb) {
      final res = await http.get(uri).timeout(const Duration(seconds: 7));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      body = utf8.decode(res.bodyBytes);
    } else {
      body = await smart_http.smartGetStringImpl(apiUrl.trim());
    }
    if (body == null || body.isEmpty) return null;
    final map = jsonDecode(body) as Map<String, dynamic>;
    return UpdateManifest.fromJson(map);
  }

  static Future<UpdateCheckResult> checkForUpdate({
    String apiUrl = defaultEndpoint,
    int currentBuild = FlozAppInfo.buildNumber,
  }) async {
    try {
      final manifest = await fetch(apiUrl);
      if (manifest == null) {
        return const UpdateCheckResult(outcome: UpdateCheckOutcome.failed);
      }
      if (manifest.isNewerThan(currentBuild)) {
        return UpdateCheckResult(
          outcome: UpdateCheckOutcome.updateAvailable,
          manifest: manifest,
        );
      }
      return UpdateCheckResult(
        outcome: UpdateCheckOutcome.upToDate,
        manifest: manifest,
      );
    } catch (_) {
      return const UpdateCheckResult(outcome: UpdateCheckOutcome.failed);
    }
  }

  static Future<String?> downloadApk(
    UpdateManifest manifest, {
    required void Function(double progress, int received, int total) onProgress,
  }) {
    if (kIsWeb || manifest.downloadUrl.isEmpty) return Future.value(null);
    return downloader.downloadApkFile(
      url: manifest.downloadUrl,
      fileName: 'nori-v${manifest.version}.apk',
      onProgress: onProgress,
    );
  }
}
