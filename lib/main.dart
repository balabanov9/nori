import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'services/error_reporter.dart';
import 'services/native_status_bridge.dart';
import 'services/update_service.dart';
import 'services/windows_system_proxy.dart';
import 'state/floz_controller.dart';
import 'theme/floz_theme.dart';
import 'ui/desktop/desktop_shell.dart';
import 'ui/floz_shell.dart';
import 'ui/widgets/error_report_sheet.dart';
import 'ui/widgets/update_sheet.dart';

final GlobalKey<NavigatorState> flozNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  final isDesktopWin = WindowsSystemProxy.isWindowsDesktop;
  String? initialDeepLink;
  bool startMinimized = false;
  for (final arg in args) {
    final t = arg.trim();
    if (t == '--minimized') startMinimized = true;
    if (t.startsWith('nori://')) initialDeepLink = t;
  }

  if (isDesktopWin) {
    await windowManager.ensureInitialized();
    const opts = WindowOptions(
      size: Size(1080, 700),
      minimumSize: Size(900, 620),
      center: true,
      backgroundColor: FlozColors.bg,
      title: 'Nori',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    await windowManager.waitUntilReadyToShow(opts, () async {
      if (!startMinimized) {
        await windowManager.show();
        await windowManager.focus();
      }
    });
  }

  // Android / Windows release ships completely clean with NO demo data.
  // Web keeps demo data for interactive review (add ?empty=1 to preview empty state).
  final seedDemo = kIsWeb && Uri.base.queryParameters['empty'] != '1';
  final controller = FlozController(seedDemo: seedDemo);
  final reporter = ErrorReportService.instance;

  Future<void> presentError(
    String source,
    String title,
    Object error,
    StackTrace? stack,
  ) async {
    final msg = error.toString();
    if (!reporter.canShowFor(source, msg)) return;
    final ctx = flozNavigatorKey.currentContext;
    if (ctx == null) return;
    final mq = MediaQuery.maybeOf(ctx);
    final dev = await reporter.collectDeviceInfo(
      screenSize: mq != null ? '${mq.size.width.round()}×${mq.size.height.round()}' : null,
      pixelRatio: mq?.devicePixelRatio.toStringAsFixed(1),
    );
    final navCtx = flozNavigatorKey.currentContext;
    if (navCtx == null || !navCtx.mounted) return;
    await showFlozErrorReportSheet(
      navCtx,
      draft: ErrorReportDraft(
        source: source,
        title: title,
        message: msg,
        stackTrace: stack?.toString() ?? '',
        deviceInfo: dev,
        appContext: controller.buildSafeErrorContext(),
      ),
      service: reporter,
    );
  }

  controller.onErrorEvent = (source, title, error, [stack]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      presentError(source, title, error, stack);
    });
  };

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      presentError(
        'flutter',
        'Ошибка интерфейса',
        details.exception,
        details.stack,
      );
    });
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      presentError('dart', 'Непредвиденный сбой', error, stack);
    });
    return true;
  };

  reporter.init().then((_) => reporter.flushQueue());
  controller.init();
  if (UpdateService.autoCheckOnLaunch && NativeStatusBridge.isSupported) {
    Future<void>.delayed(const Duration(seconds: 2), () async {
      final res = await UpdateService.checkForUpdate();
      if (res.outcome == UpdateCheckOutcome.updateAvailable && res.manifest != null) {
        final ctx = flozNavigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          await showFlozUpdateSheet(ctx, manifest: res.manifest);
        }
      }
    });
  }
  runApp(
    FlozVpnApp(
      controller: controller,
      navigatorKey: flozNavigatorKey,
      useDesktopShell: isDesktopWin,
      initialDeepLink: initialDeepLink,
    ),
  );
}

class FlozVpnApp extends StatelessWidget {
  const FlozVpnApp({
    super.key,
    required this.controller,
    this.initialTab = 0,
    this.animateAmbient = true,
    this.navigatorKey,
    this.useDesktopShell = false,
    this.initialDeepLink,
  });

  final FlozController controller;
  final int initialTab;
  final bool animateAmbient;
  final GlobalKey<NavigatorState>? navigatorKey;
  final bool useDesktopShell;
  final String? initialDeepLink;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Nori',
      debugShowCheckedModeBanner: false,
      theme: FlozTheme.dark(),
      home: useDesktopShell
          ? NoriDesktopShell(
              ctrl: controller,
              initialIndex: initialTab,
              initialDeepLink: initialDeepLink,
            )
          : FlozShell(
              ctrl: controller,
              initialIndex: initialTab,
              animateAmbient: animateAmbient,
            ),
    );
  }
}
