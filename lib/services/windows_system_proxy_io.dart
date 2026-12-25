import 'dart:ffi';
import 'dart:io';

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
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings';
  static const _runKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _bypassList =
      'localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;'
      '172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;'
      '172.28.*;172.29.*;172.30.*;172.31.*;192.168.*;<local>';

  static bool get isWindowsDesktop => Platform.isWindows;

  static void _notifyWinInetChanged() {
    if (!Platform.isWindows) return;
    try {
      final lib = DynamicLibrary.open('wininet.dll');
      final fn = lib.lookupFunction<_InternetSetOptionNative, _InternetSetOptionDart>(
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

  static Future<bool> enableSystemProxy(int port) async {
    if (!Platform.isWindows) return false;
    try {
      await Process.run('reg', [
        'add',
        _inetKey,
        '/v',
        'ProxyEnable',
        '/t',
        'REG_DWORD',
        '/d',
        '1',
        '/f',
      ], runInShell: false);
      await Process.run('reg', [
        'add',
        _inetKey,
        '/v',
        'ProxyServer',
        '/t',
        'REG_SZ',
        '/d',
        '127.0.0.1:$port',
        '/f',
      ], runInShell: false);
      await Process.run('reg', [
        'add',
        _inetKey,
        '/v',
        'ProxyOverride',
        '/t',
        'REG_SZ',
        '/d',
        _bypassList,
        '/f',
      ], runInShell: false);
      _notifyWinInetChanged();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> disableSystemProxy() async {
    if (!Platform.isWindows) return false;
    try {
      await Process.run('reg', [
        'add',
        _inetKey,
        '/v',
        'ProxyEnable',
        '/t',
        'REG_DWORD',
        '/d',
        '0',
        '/f',
      ], runInShell: false);
      _notifyWinInetChanged();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> relaunchAsAdmin() async {
    if (!Platform.isWindows) return false;
    try {
      final exe = Platform.resolvedExecutable.replaceAll("'", "''");
      final res = await Process.run(
        'powershell',
        [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-Command',
          "Start-Process -FilePath '$exe' -Verb RunAs",
        ],
        runInShell: false,
      );
      return res.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isAutoStartEnabled() async {
    if (!Platform.isWindows) return false;
    try {
      final res = await Process.run(
        'reg',
        ['query', _runKey, '/v', 'Nori'],
        runInShell: false,
      );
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
        final res = await Process.run(
          'reg',
          ['add', _runKey, '/v', 'Nori', '/t', 'REG_SZ', '/d', '"$exe" --minimized', '/f'],
          runInShell: false,
        );
        return res.exitCode == 0;
      } else {
        await Process.run(
          'reg',
          ['delete', _runKey, '/v', 'Nori', '/f'],
          runInShell: false,
        );
        return true;
      }
    } catch (_) {
      return false;
    }
  }
}
