import 'routes_screen.dart';
import '../widgets/apple_glass_dialog.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/error_reporter.dart';
import '../../services/native_status_bridge.dart';
import '../../services/update_service.dart';
import '../../state/floz_controller.dart';
import '../../theme/festive_season.dart';
import '../../theme/floz_theme.dart';
import '../widgets/about_sheet.dart';
import '../widgets/nori_crypto_sheet.dart';
import '../widgets/error_report_sheet.dart';
import '../widgets/ios_group.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/press_scale.dart';
import '../widgets/update_sheet.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.ctrl});

  final FlozController ctrl;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  static const _dnsList = ['1.1.1.1', '8.8.8.8', '9.9.9.9', '94.140.14.14'];

  String _updateState = 'idle'; // idle | checking | latest | failed
  FlozController get ctrl => widget.ctrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ctrl.refreshIslandPermission();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ctrl.refreshIslandPermission();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _runUpdateCheck() async {
    if (_updateState == 'checking') return;
    setState(() => _updateState = 'checking');
    final res = await UpdateService.checkForUpdate();
    if (!mounted) return;
    if (res.outcome == UpdateCheckOutcome.updateAvailable && res.manifest != null) {
      setState(() => _updateState = 'idle');
      await showFlozUpdateSheet(context, manifest: res.manifest);
    } else if (res.outcome == UpdateCheckOutcome.upToDate) {
      setState(() => _updateState = 'latest');
    } else {
      setState(() => _updateState = 'failed');
    }
  }

  Future<void> _showKillSwitchSheet() async {
    final open = await showFlozAppleDialog<bool>(
      context: context,
      title: 'Kill Switch (Постоянный VPN)',
      message:
          'Чтобы трафик не уходил напрямую при обрыве туннеля, включите системную защиту Android:\n\n'
          '1. Откройте настройки VPN и нажмите шестерёнку рядом с Nori.\n'
          '2. Включите «Постоянный VPN» и «Блокировать подключения без VPN».\n\n'
          'Совместимость с правилами:\n'
          '• «Сайты напрямую» (РФ-домены, банки, max.ru) идут через Xray и работают вместе с Kill Switch.\n'
          '• «Приложения напрямую» (исключения приложений) блокируются Android при включённом Kill Switch.',
      primaryLabel: 'Настройки VPN',
      primaryValue: true,
      secondaryLabel: 'Закрыть',
      secondaryValue: false,
    );
    if (open == true) {
      await NativeStatusBridge.openVpnSettings();
    }
  }

  Future<void> _openTestErrorSheet() async {
    final mq = MediaQuery.of(context);
    final dev = await ErrorReportService.instance.collectDeviceInfo(
      screenSize: '${mq.size.width.round()}×${mq.size.height.round()}',
      pixelRatio: mq.devicePixelRatio.toStringAsFixed(1),
    );
    if (!mounted) return;
    await showFlozErrorReportSheet(
      context,
      draft: ErrorReportDraft.previewSample(
        deviceInfo: dev,
        appContext: ctrl.buildSafeErrorContext(),
      ),
    );
  }

  Future<void> _editEndpointDialog() async {
    final reporter = ErrorReportService.instance;
    final textCtrl = TextEditingController(text: reporter.endpoint);
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Закрыть',
      barrierColor: const Color(0xAA020504),
      transitionDuration: const Duration(milliseconds: 240),
      transitionBuilder: (_, anim, __, child) {
        final c = CurvedAnimation(
          parent: anim,
          curve: const Cubic(0.22, 1.0, 0.36, 1.0),
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(c),
            child: RepaintBoundary(child: child),
          ),
        );
      },
      pageBuilder: (ctx, _, __) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Center(
            child: Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 356),
                  child: LiquidGlass(
                    borderRadius: 26,
                    enableBlur: false,
                    shadow: false,
                    tint: const Color(0xEB15211C),
                    tintBottom: const Color(0xF50B110E),
                    rimColor: const Color(0x4DFFFFFF),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Сервер отчётов',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: FlozColors.ink,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'Адрес для отправки отчётов об ошибках',
                          style: TextStyle(fontSize: 12.2, color: FlozColors.secondary),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: textCtrl,
                          keyboardType: TextInputType.url,
                          style: const TextStyle(fontSize: 13.2, color: FlozColors.ink),
                          decoration: const InputDecoration(
                            hintText: ErrorReportService.defaultEndpoint,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            TextButton(
                              onPressed: () {
                                textCtrl.text = ErrorReportService.defaultEndpoint;
                              },
                              child: const Text(
                                'Сброс',
                                style: TextStyle(color: FlozColors.secondary),
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: const Text(
                                'Отмена',
                                style: TextStyle(color: FlozColors.secondary),
                              ),
                            ),
                            const SizedBox(width: 6),
                            FilledButton(
                              onPressed: () async {
                                await reporter.setEndpoint(textCtrl.text);
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              },
                              child: const Text('Сохранить'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    textCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ctrl.settings;
    final coreOnline = ctrl.canAttemptConnection && ctrl.xrayStatus.isReady;

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: ErrorReportService.instance,
        builder: (_, __) {
          final reporter = ErrorReportService.instance;
          final host = Uri.tryParse(reporter.endpoint)?.host ?? reporter.endpoint;

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 118),
            children: [
              const Text(
                'Настройки',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 18),

              IosGroup(
                header: 'Статус защиты',
                footer: !ctrl.canAttemptConnection
                    ? 'В этой сборке доступен только интерфейс. Трафик устройства не защищён.'
                    : NativeStatusBridge.isIOS
                    ? 'При первом подключении разрешите iOS добавить конфигурацию VPN. Запускайте VPN из Nori.'
                    : NativeStatusBridge.supportsVpn
                    ? 'Ядро Xray вшито и готово к работе. Добавьте подписку через «+» и нажмите «Подключить».'
                    : 'Это веб-превью интерфейса. В Android APK уже вшито ядро Xray и системный туннель.',
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        SquircleIcon(
                          icon: Icons.memory_rounded,
                          color: coreOnline
                              ? FlozColors.mint
                              : const Color(0xFF3A3021),
                          iconColor: coreOnline
                              ? const Color(0xFF041320)
                              : FlozColors.amber,
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                coreOnline
                                    ? 'Движок VPN запущен'
                                    : NativeStatusBridge.supportsVpn
                                        ? 'Ядро Xray вшито · готово'
                                        : ctrl.canAttemptConnection
                                            ? 'Веб-режим (Xray в Android APK)'
                                            : 'VPN недоступен',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                coreOnline
                                    ? 'Туннель активен · действуют правила маршрутизации'
                                    : NativeStatusBridge.isIOS
                                        ? 'Network Extension · iOS'
                                    : NativeStatusBridge.supportsVpn
                                        ? 'v26.12.22 · arm64-v8a'
                                        : ctrl.canAttemptConnection
                                            ? 'Запустится на телефоне при подключении'
                                            : 'Туннель не подключён',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: FlozColors.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: ctrl.checkingCore
                              ? null
                              : () async {
                                  final msg = await ctrl.checkXrayCore();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(msg)),
                                    );
                                  }
                                },
                          child: ctrl.checkingCore
                              ? const CupertinoActivityIndicator(radius: 8)
                              : const Text('Проверить'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              IosGroup(
                header: 'Скорость и удобство',
                footer:
                    'Приложение само подбирает самую быструю локацию и не включает лишние опции там, где они могут замедлить связь.',
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.flash_on_rounded,
                          color: Color(0xFF0284C7),
                        ),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Text(
                            'Выбирать самый быстрый',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                        ),
                        CupertinoSwitch(
                          value: s.autoPickFastest,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) {
                            if (v) {
                              ctrl.enableAutoPickAndSelect();
                            } else {
                              ctrl.updateSettings((x) => x.autoPickFastest = false);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const Divider(indent: 57),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.network_check_rounded,
                          color: Color(0xFF2D6F91),
                        ),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Text(
                            'Проверять сервисы при старте',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                        ),
                        CupertinoSwitch(
                          value: s.autoCheckOnConnect,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) =>
                              ctrl.updateSettings((x) => x.autoCheckOnConnect = v),
                        ),
                      ],
                    ),
                  ),
                  const Divider(indent: 57),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.layers_outlined,
                          color: Color(0xFF4F5D8C),
                        ),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Text(
                            'Ускорение мелких запросов',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                        ),
                        CupertinoSwitch(
                          value: s.muxEnabled,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) =>
                              ctrl.updateSettings((x) => x.muxEnabled = v),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              IosGroup(
                header: 'Устройство и подписка',
                footer:
                    'Уникальный номер помогает сервису отличать ваш телефон от других устройств в подписке.',
                children: [
                  PressScale(
                    scale: 0.985,
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: ctrl.deviceHwid));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('ID устройства скопирован')),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          const SquircleIcon(
                            icon: Icons.fingerprint_rounded,
                            color: Color(0xFF162538),
                            iconColor: FlozColors.mint,
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'ID этого устройства',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                                ),
                                Text(
                                  ctrl.deviceHwid,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: FlozColors.secondary,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.copy_rounded, size: 18, color: FlozColors.tertiary),
                        ],
                      ),
                    ),
                  ),
                  const Divider(indent: 57),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.badge_outlined,
                          color: Color(0xFF285F4B),
                        ),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Text(
                            'Передавать ID при обновлении',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                        ),
                        CupertinoSwitch(
                          value: s.sendHwid,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) => ctrl.updateSettings((x) => x.sendHwid = v),
                        ),
                      ],
                    ),
                  ),
                  const Divider(indent: 57),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.sync_rounded,
                          color: Color(0xFF2D6F91),
                        ),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Text(
                            'Автообновление подписки',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                        ),
                        CupertinoSwitch(
                          value: s.autoUpdateSubs,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) =>
                              ctrl.updateSettings((x) => x.autoUpdateSubs = v),
                        ),
                      ],
                    ),
                  ),
                  const Divider(indent: 57),
                  PressScale(
                    scale: 0.985,
                    onTap: NativeStatusBridge.openBatterySettings,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(
                        children: [
                          SquircleIcon(
                            icon: Icons.battery_saver_rounded,
                            color: Color(0xFF0369A1),
                          ),
                          SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Работа в фоне (батарея)',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                                ),
                                SizedBox(height: 1),
                                Text(
                                  'Отключи ограничения, чтобы система не рвала VPN',
                                  style: TextStyle(fontSize: 11.6, color: FlozColors.secondary),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                        ],
                      ),
                    ),
                  ),
                  const Divider(indent: 57),
                  PressScale(
                    scale: 0.985,
                    onTap: _showKillSwitchSheet,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(
                        children: [
                          SquircleIcon(
                            icon: Icons.gpp_good_rounded,
                            color: Color(0xFF0F766E),
                          ),
                          SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Kill Switch (Постоянный VPN)',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                                ),
                                SizedBox(height: 1),
                                Text(
                                  'Блокировка трафика без VPN в настройках Android',
                                  style: TextStyle(fontSize: 11.6, color: FlozColors.secondary),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              IosGroup(
                header: 'Оформление и анимации',
                footer:
                    'Отключение фоновой анимации и сезонного снега делает интерфейс спокойнее и экономит заряд батареи.',
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.auto_awesome_rounded,
                          color: Color(0xFF1E3A5F),
                        ),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Фоновые эффекты',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                              SizedBox(height: 1),
                              Text(
                                'Плавное свечение и движение фона',
                                style: TextStyle(fontSize: 11.6, color: FlozColors.secondary),
                              ),
                            ],
                          ),
                        ),
                        CupertinoSwitch(
                          value: s.ambientEffects,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) =>
                              ctrl.updateSettings((x) => x.ambientEffects = v),
                        ),
                      ],
                    ),
                  ),
                  const Divider(indent: 57),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.ac_unit_rounded,
                          color: Color(0xFF1D4ED8),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Новогодний снег',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                FestiveSeason.isDecember()
                                    ? 'Сезонный снегопад на фоне'
                                    : 'Включается автоматически в декабре',
                                style: const TextStyle(
                                  fontSize: 11.6,
                                  color: FlozColors.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        CupertinoSwitch(
                          value: s.seasonalSnow,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) =>
                              ctrl.updateSettings((x) => x.seasonalSnow = v),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              IosGroup(
                header: 'Hysteria2 · профиль полосы (Brutal)',
                footer:
                    'Если в подписке не заданы up/down, выбор полосы ускоряет Hysteria2 на потерях LTE.',
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: const [
                        (0, 0, 'Авто'),
                        (50, 200, '50 / 200 Мбит/с'),
                        (100, 300, '100 / 300 Мбит/с'),
                        (200, 500, '200 / 500 Мбит/с'),
                      ].map((preset) {
                        final active =
                            s.hy2UpMbps == preset.$1 && s.hy2DownMbps == preset.$2;
                        return PressScale(
                          scale: 0.94,
                          onTap: () => ctrl.updateSettings((x) {
                            x.hy2UpMbps = preset.$1;
                            x.hy2DownMbps = preset.$2;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: active ? FlozColors.mintTint : FlozColors.cardElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active ? FlozColors.mint : FlozColors.hairline,
                              ),
                            ),
                            child: Text(
                              preset.$3,
                              style: TextStyle(
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                color: active ? FlozColors.mint : FlozColors.ink,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              IosGroup(
                header: 'Безопасный DNS',
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _dnsList.map((ip) {
                        final active = s.dnsServer == ip;
                        return PressScale(
                          scale: 0.94,
                          onTap: () => ctrl.updateSettings((x) => x.dnsServer = ip),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: active ? FlozColors.mintTint : FlozColors.cardElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active ? FlozColors.mint : FlozColors.hairline,
                              ),
                            ),
                            child: Text(
                              ip,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: active ? FlozColors.mint : FlozColors.ink,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Clean public System & Updates section (no developer knobs exposed)
              IosGroup(
                header: 'Ссылки Nori',
                children: [
                  ListTile(
                    leading: const SquircleIcon(
                      icon: Icons.lock_outline_rounded,
                      color: Color(0xFF0284C7),
                    ),
                    title: const Text('Зашифровать ссылку'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showNoriEncryptSheet(context),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              IosGroup(
                header: 'Система и обновления',
                footer:
                    'Отчёты об ошибках отправляются только с вашего согласия — ссылки подписок и ключи всегда скрываются.',
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.vibration_rounded,
                          color: Color(0xFF4F5D8C),
                        ),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Text(
                            'Виброотклик при нажатиях',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                        ),
                        CupertinoSwitch(
                          value: s.haptics,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) => ctrl.updateSettings((x) => x.haptics = v),
                        ),
                      ],
                    ),
                  ),
                  const Divider(indent: 57),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const SquircleIcon(
                          icon: Icons.shield_outlined,
                          color: Color(0xFF285F4B),
                          iconColor: FlozColors.mintSoft,
                        ),
                        const SizedBox(width: 13),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Отчёты об ошибках',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                              Text(
                                'Помогать улучшать стабильность',
                                style: TextStyle(fontSize: 11.5, color: FlozColors.secondary),
                              ),
                            ],
                          ),
                        ),
                        CupertinoSwitch(
                          value: reporter.promptEnabled,
                          activeTrackColor: FlozColors.mint,
                          onChanged: (v) => reporter.setPromptEnabled(v),
                        ),
                      ],
                    ),
                  ),
                  if (ctrl.canAttemptConnection && !NativeStatusBridge.isIOS) const Divider(indent: 57),
                  if (ctrl.canAttemptConnection && !NativeStatusBridge.isIOS) PressScale(
                    scale: 0.985,
                    onTap: _runUpdateCheck,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(
                        children: [
                          const SquircleIcon(
                            icon: Icons.system_update_rounded,
                            color: Color(0xFF17362A),
                            iconColor: FlozColors.mint,
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Проверить обновления',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                                ),
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: Text(
                                    _updateState == 'checking'
                                        ? 'Проверяем версию...'
                                        : _updateState == 'latest'
                                            ? 'У вас последняя версия'
                                            : _updateState == 'failed'
                                                ? 'Сервер обновлений недоступен'
                                                : 'Текущая версия ${FlozAppInfo.version}',
                                    key: ValueKey(_updateState),
                                    style: TextStyle(
                                      fontSize: 11.6,
                                      color: _updateState == 'latest'
                                          ? FlozColors.mintMid
                                          : _updateState == 'failed'
                                              ? FlozColors.amber
                                              : FlozColors.secondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 260),
                            switchInCurve: Curves.easeOutBack,
                            child: _updateState == 'checking'
                                ? const CupertinoActivityIndicator(
                                    key: ValueKey('chk'),
                                    radius: 9,
                                    color: FlozColors.mintSoft,
                                  )
                                : _updateState == 'latest'
                                    ? const Icon(
                                        Icons.check_circle_rounded,
                                        key: ValueKey('ok'),
                                        size: 20,
                                        color: FlozColors.mint,
                                      )
                                    : Container(
                                        key: const ValueKey('pill'),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: FlozColors.mintTint,
                                          borderRadius: BorderRadius.circular(99),
                                          border: Border.all(
                                            color: FlozColors.mint.withValues(alpha: 0.36),
                                          ),
                                        ),
                                        child: const Text(
                                          'Проверить',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: FlozColors.mintSoft,
                                          ),
                                        ),
                                      ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(indent: 57),
                  PressScale(
                    scale: 0.985,
                    onTap: () async {
                      await ctrl.resetDemoData();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Настройки сброшены')),
                        );
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      child: Row(
                        children: [
                          const SquircleIcon(
                            icon: Icons.restore_rounded,
                            color: Color(0xFF3E1F22),
                            iconColor: FlozColors.coral,
                          ),
                          const SizedBox(width: 13),
                          Text(
                            NativeStatusBridge.supportsVpn
                                ? 'Сбросить данные'
                                : 'Сбросить к демо-данным',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: FlozColors.coral,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // Hidden developer tools (unlocked ONLY via 7 taps on "Версия" in "О приложении")
              if (reporter.devModeEnabled) ...[
                const SizedBox(height: 20),
                IosGroup(
                  header: 'Для разработчика',
                  footer:
                      'Раздел скрыт в обычном режиме. Открывается семью нажатиями на «Версия» в окне «О приложении».',
                  children: [
                    PressScale(
                      scale: 0.985,
                      onTap: _editEndpointDialog,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        child: Row(
                          children: [
                            const SquircleIcon(
                              icon: Icons.cloud_upload_outlined,
                              color: Color(0xFF1F2E36),
                              iconColor: Color(0xFF7FD1FF),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Сервер отчётов',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                                  ),
                                  Text(
                                    reporter.queuedCount > 0
                                        ? '$host · в очереди: ${reporter.queuedCount}'
                                        : host,
                                    style: TextStyle(
                                      fontSize: 11.8,
                                      color: reporter.queuedCount > 0
                                          ? FlozColors.amber
                                          : FlozColors.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (reporter.queuedCount > 0)
                              TextButton(
                                onPressed: () async {
                                  final n = await reporter.flushQueue();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          n > 0
                                              ? 'Отправлено отчётов: $n'
                                              : 'Сервер пока недоступен',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                child: const Text('Повторить'),
                              )
                            else
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: FlozColors.tertiary,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(indent: 57),
                    PressScale(
                      scale: 0.985,
                      onTap: _openTestErrorSheet,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            SquircleIcon(
                              icon: Icons.science_outlined,
                              color: Color(0xFF3A3021),
                              iconColor: FlozColors.amber,
                            ),
                            SizedBox(width: 13),
                            Expanded(
                              child: Text(
                                'Проверить окно ошибки',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                          ],
                        ),
                      ),
                    ),
                    const Divider(indent: 57),
                    PressScale(
                      scale: 0.985,
                      onTap: () => showFlozConfigSheet(context, ctrl),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            SquircleIcon(
                              icon: Icons.data_object_rounded,
                              color: Color(0xFF162538),
                              iconColor: FlozColors.mint,
                            ),
                            SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Конфиг Xray JSON',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                                  ),
                                  Text(
                                    'Ручные ключи (vless://, hy2://) доступны в «+»',
                                    style: TextStyle(fontSize: 11.4, color: FlozColors.secondary),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                          ],
                        ),
                      ),
                    ),
                    const Divider(indent: 57),
                    PressScale(
                      scale: 0.985,
                      onTap: () async {
                        await showFlozAppleDialog<String>(
                          context: context,
                          title: 'Превью Nori Dialog',
                          message:
                              'Проверка Apple iOS 26 Liquid Glass окна в сапфирово-ледяных тонах Nori.',
                          secondaryLabel: 'О проекте',
                          secondaryValue: 'about',
                          primaryLabel: 'Готово',
                          primaryValue: 'ok',
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            SquircleIcon(
                              icon: Icons.layers_outlined,
                              color: Color(0xFF102C4A),
                              iconColor: FlozColors.mintSoft,
                            ),
                            SizedBox(width: 13),
                            Expanded(
                              child: Text(
                                'Превью Apple-диалога Nori',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                          ],
                        ),
                      ),
                    ),
                    const Divider(indent: 57),
                    PressScale(
                      scale: 0.985,
                      onTap: () async {
                        final mq = MediaQuery.of(context);
                        final dev = await reporter.collectDeviceInfo(
                          screenSize: '${mq.size.width.round()}×${mq.size.height.round()}',
                          pixelRatio: mq.devicePixelRatio.toStringAsFixed(1),
                        );
                        final lines = [
                          'Nori ${FlozAppInfo.version} (${FlozAppInfo.buildNumber})',
                          'Core: ${FlozAppInfo.coreVersion}',
                          ...dev.entries.map((e) => '${e.key}: ${e.value}'),
                          'servers: ${ctrl.servers.length}, subs: ${ctrl.subscriptions.length}',
                          'status: ${ctrl.status.name}, blockQuic: ${ctrl.settings.blockQuic}',
                        ].join('\n');
                        await Clipboard.setData(ClipboardData(text: lines));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Диагностика скопирована (без ключей)')),
                          );
                        }
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            SquircleIcon(
                              icon: Icons.copy_all_rounded,
                              color: Color(0xFF15293A),
                              iconColor: FlozColors.mintMid,
                            ),
                            SizedBox(width: 13),
                            Expanded(
                              child: Text(
                                'Скопировать диагностику',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                          ],
                        ),
                      ),
                    ),
                    if (ctrl.canAttemptConnection && !NativeStatusBridge.isIOS) const Divider(indent: 57),
                    if (ctrl.canAttemptConnection && !NativeStatusBridge.isIOS) PressScale(
                      scale: 0.985,
                      onTap: () => showFlozUpdateSheet(context),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            SquircleIcon(
                              icon: Icons.auto_awesome_outlined,
                              color: Color(0xFF162538),
                              iconColor: FlozColors.mintSoft,
                            ),
                            SizedBox(width: 13),
                            Expanded(
                              child: Text(
                                'Превью окна обновления',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                          ],
                        ),
                      ),
                    ),
                    const Divider(indent: 57),
                    PressScale(
                      scale: 0.985,
                      onTap: () async {
                        await reporter.setDevModeEnabled(false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Режим разработчика выключен')),
                          );
                        }
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            SquircleIcon(
                              icon: Icons.visibility_off_outlined,
                              color: Color(0xFF282E2B),
                              iconColor: FlozColors.secondary,
                            ),
                            SizedBox(width: 13),
                            Text(
                              'Скрыть меню разработчика',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: FlozColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 18),

              // Interactive Liquid Glass "About Nori" footer trigger
              Center(
                child: PressScale(
                  scale: 0.96,
                  onTap: () => showFlozAboutSheet(context),
                  child: LiquidGlass(
                    borderRadius: 18,
                    blur: 18,
                    shadow: false,
                    tint: const Color(0x16FFFFFF),
                    tintBottom: const Color(0x0F0A1220),
                    rimColor: const Color(0x28FFFFFF),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_outlined,
                          size: 14,
                          color: FlozColors.mintMid,
                        ),
                        SizedBox(width: 7),
                        Text(
                          FlozAppInfo.copyright,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: FlozColors.secondary,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 15,
                          color: FlozColors.tertiary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
