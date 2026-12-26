import 'dart:ffi';
import 'dart:io';

import 'package:win32_registry/win32_registry.dart';

typedef _InternetSetOptionNative = Int32 Function(
  Pointer<Void> hInternet,
  Uint32 dwOption,
  Pointer<Void> lpBuffer,
  Uint32 dwBufferLength,
);
typedef _InternetSetOptionDart = int Function(
  Pointer<Void> hInternet,
  int dwOption,
  Pointer<Void> lpBuffer,
  int dwBufferLength,
);

typedef _IsUserAnAdminNative = Int32 Function();
typedef _IsUserAnAdminDart = int Function();

/// Native Windows System Proxy (HKCU + WinINet instant refresh), UAC check, and auto-start.
class WindowsSystemProxyImpl {
  static const _inetKey =
      r'Software\Microsoft\Windows\CurrentVersion\Internet Settings';
  static const _runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _bypassList =
      'localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;'
      '172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;'
      '172.28.*;172.29.*;172.30.*;172.31.*;192.168.*;<local>';

  static bool get isWindowsDesktop => Platform.isWindows;

  static void _notifyWinInetChanged() {
    if (!Platform.isWindows) return;
    try {
      final lib = DynamicLibrary.open('wininet.dll');
      final fn = lib
          .lookupFunction<_InternetSetOptionNative, _InternetSetOptionDart>(
            'InternetSetOptionW',
          );
      // INTERNET_OPTION_SETTINGS_CHANGED (39) & INTERNET_OPTION_REFRESH (37)
      fn(nullptr, 39, nullptr, 0);
      fn(nullptr, 37, nullptr, 0);
    } catch (_) {}
  }

  static bool isRunningAsAdmin() {
    if (!Platform.isWindows) return false;
    try {
      final lib = DynamicLibrary.open('shell32.dll');
      final fn = lib.lookupFunction<_IsUserAnAdminNative, _IsUserAnAdminDart>(
        'IsUserAnAdmin',
      );
      return fn() != 0;
    } catch (_) {
      return false;
    }
  }

  static final _session = ProxySession();

  static bool _changeProxy(int? port) {
    if (!Platform.isWindows) return false;
    if (port == null && !_session.ownsProxy) return true;
    try {
      final key = CURRENT_USER.open(
        _inetKey,
        config: const RegistryOpenConfig(access: .readWrite),
      );
      try {
        return _session.apply(
          port: port,
          read: (name) => key.getValue(name, expandPaths: false),
          write: (name, value) {
            if (value == null) {
              key.removeValue(name);
            } else {
              key.setValue(name, value);
            }
          },
        );
      } finally {
        key.close();
        _notifyWinInetChanged();
      }
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enableSystemProxy(int port) async => _changeProxy(port);
  static Future<bool> disableSystemProxy() async => _changeProxy(null);

  static Future<bool> relaunchAsAdmin() async {
    if (!Platform.isWindows) return false;
    try {
      final exe = Platform.resolvedExecutable.replaceAll("'", "''");
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-WindowStyle',
        'Hidden',
        '-Command',
        "Start-Process -FilePath '$exe' -Verb RunAs",
      ], runInShell: false);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isAutoStartEnabled() async {
    if (!Platform.isWindows) return false;
    try {
      final res = await Process.run('reg', [
        'query',
        _runKey,
        '/v',
        'Nori',
      ], runInShell: false);
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setAutoStart(bool enabled) async {
    if (!Platform.isWindows) return false;
    try {
      if (enabled) {
        final exe = Platform.resolvedExecutable;
        final res = await Process.run('reg', [
          'add',
          _runKey,
          '/v',
          'Nori',
          '/t',
          'REG_SZ',
          '/d',
          '"$exe" --minimized',
          '/f',
        ], runInShell: false);
        return res.exitCode == 0;
      } else {
        await Process.run('reg', [
          'delete',
          _runKey,
          '/v',
          'Nori',
          '/f',
        ], runInShell: false);
        return true;
      }
    } catch (_) {
      return false;
    }
  }
}

/// Keep the original values and types for this session. Never turn off a
/// proxy configured by another application after Nori connected.
class ProxySession {
  Map<String, RegistryValue?>? _original;
  Map<String, RegistryValue?>? _applied;

  bool get ownsProxy => _original != null;

  bool apply({
    required int? port,
    required RegistryValue? Function(String) read,
    required void Function(String, RegistryValue?) write,
  }) {
    if (port == null && !ownsProxy) return true;
    const keys = ['ProxyServer', 'ProxyOverride', 'ProxyEnable'];
    final before = {for (final key in keys) key: read(key)};
    final applied = _applied;
    if (applied != null &&
        (before['ProxyServer'] != applied['ProxyServer'] ||
            before['ProxyEnable'] != applied['ProxyEnable'])) {
      _original = null;
      _applied = null;
      return port == null;
    }
    // A user can edit the bypass list without replacing our local proxy.
    if (applied != null &&
        before['ProxyOverride'] != applied['ProxyOverride']) {
      _original!['ProxyOverride'] = before['ProxyOverride'];
    }
    final next = port == null
        ? _original!
        : <String, RegistryValue?>{
            'ProxyServer': RegistryValue.string('127.0.0.1:$port'),
            'ProxyOverride': applied != null
                ? before['ProxyOverride']
                : const RegistryValue.string(
                    WindowsSystemProxyImpl._bypassList,
                  ),
            'ProxyEnable': const RegistryValue.dword(1),
          };
    final changed = <String>[];
    try {
      for (final k in keys) {
        if (next[k] == before[k]) continue;
        write(k, next[k]);
        changed.add(k);
      }
    } catch (_) {
      for (final k in changed.reversed) {
        try {
          write(k, before[k]);
        } catch (_) {}
      }
      return false;
    }
    _original = port == null ? null : (_original ?? before);
    _applied = port == null ? null : next;
    return true;
  }
}
