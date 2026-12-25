import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'services/error_reporter.dart';
import 'services/native_status_bridge.dart';
import 'services/update_service.dart';
import 'state/floz_controller.dart';
import 'theme/floz_theme.dart';
import 'ui/floz_shell.dart';
import 'ui/widgets/error_report_sheet.dart';
import 'ui/widgets/update_sheet.dart';

final GlobalKey<NavigatorState> flozNavigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Android APK ships completely clean with NO demo data.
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
  runApp(FlozVpnApp(controller: controller, navigatorKey: flozNavigatorKey));
}

class FlozVpnApp extends StatelessWidget {
  const FlozVpnApp({
    super.key,
    required this.controller,
    this.initialTab = 0,
    this.animateAmbient = true,
    this.navigatorKey,
  });

  final FlozController controller;
  final int initialTab;
  final bool animateAmbient;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Nori',
      debugShowCheckedModeBanner: false,
      theme: FlozTheme.dark(),
      home: FlozShell(
        ctrl: controller,
        initialIndex: initialTab,
        animateAmbient: animateAmbient,
      ),
    );
  }
}
