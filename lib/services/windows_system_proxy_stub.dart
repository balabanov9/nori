class WindowsSystemProxyImpl {
  static bool get isWindowsDesktop => false;
  static bool isRunningAsAdmin() => false;
  static Future<bool> enableSystemProxy(int port) async => false;
  static Future<bool> disableSystemProxy() async => false;
  static Future<bool> relaunchAsAdmin() async => false;
  static Future<bool> isAutoStartEnabled() async => false;
  static Future<bool> setAutoStart(bool enabled) async => false;
}
