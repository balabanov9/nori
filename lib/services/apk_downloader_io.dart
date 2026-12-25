import 'dart:async';
import 'dart:io';

import 'native_status_bridge.dart';

/// Streams an APK download reliably even when FlozVPN's VPN tunnel is active.
///
/// Because FlozVpnService excludes our own package from TUN to prevent loops,
/// direct downloads bypass the VPN and can fail on ISP/Cloudflare blocks.
/// When VPN is running, this tries local Xray HTTP proxy (127.0.0.1:10809) first,
/// then falls back to direct connection, with per-chunk idle timeout.
Future<String?> downloadApkFile({
  required String url,
  required String fileName,
  required void Function(double progress, int received, int total) onProgress,
  int httpProxyPort = 10809,
}) async {
  final dirPath = await NativeStatusBridge.getUpdatesCacheDir();
  if (dirPath == null || dirPath.isEmpty) return null;
  final dir = Directory(dirPath);
  if (!dir.existsSync()) dir.createSync(recursive: true);

  final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final dest = File('$dirPath/$safeName');
  final tmp = File('$dirPath/$safeName.part');

  final vpnOn = NativeStatusBridge.isSupported && await NativeStatusBridge.isVpnRunning();
  final attempts = vpnOn ? <bool>[true, false] : <bool>[false];

  for (final useProxy in attempts) {
    if (tmp.existsSync()) {
      try {
        tmp.deleteSync();
      } catch (_) {}
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    if (useProxy) {
      client.findProxy = (_) => 'PROXY 127.0.0.1:$httpProxyPort';
    }
    IOSink? sink;
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 15));
      req.headers.set(HttpHeaders.userAgentHeader, 'FlozVPN/0.23');
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        continue;
      }
      final total = res.contentLength > 0 ? res.contentLength : 0;
      var received = 0;
      sink = tmp.openWrite();
      var lastReport = DateTime.now();

      await for (final chunk in res.timeout(const Duration(seconds: 25))) {
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastReport).inMilliseconds >= 80) {
          lastReport = now;
          onProgress(
            total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0,
            received,
            total,
          );
        }
      }

      if (received < 100_000) {
        // Incomplete/error HTML body — try next route
        continue;
      }
      await sink.flush();
      await sink.close();
      sink = null;
      onProgress(1.0, received, total > 0 ? total : received);
      if (dest.existsSync()) dest.deleteSync();
      await tmp.rename(dest.path);
      return dest.path;
    } catch (_) {
      // Clean partial file and fall through to next attempt
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      client.close(force: true);
    }
  }

  if (tmp.existsSync()) {
    try {
      tmp.deleteSync();
    } catch (_) {}
  }
  return null;
}
