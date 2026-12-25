import 'windows_system_proxy_stub.dart'
    if (dart.library.io) 'windows_system_proxy_io.dart' as impl;

class WindowsSystemProxy {
  static bool get isWindowsDesktop => impl.WindowsSystemProxyImpl.isWindowsDesktop;
  static bool isRunningAsAdmin() => impl.WindowsSystemProxyImpl.isRunningAsAdmin();
  static Future<bool> enableSystemProxy(int port) =>
      impl.WindowsSystemProxyImpl.enableSystemProxy(port);
  static Future<bool> disableSystemProxy() =>
      impl.WindowsSystemProxyImpl.disableSystemProxy();
  static Future<bool> relaunchAsAdmin() =>
      impl.WindowsSystemProxyImpl.relaunchAsAdmin();
  static Future<bool> isAutoStartEnabled() =>
      impl.WindowsSystemProxyImpl.isAutoStartEnabled();
  static Future<bool> setAutoStart(bool enabled) =>
      impl.WindowsSystemProxyImpl.setAutoStart(enabled);
}
