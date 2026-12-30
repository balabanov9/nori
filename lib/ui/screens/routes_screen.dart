import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/native_status_bridge.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../widgets/ios_group.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/press_scale.dart';

/// Clean Apple iOS 26 Liquid Glass viewer & validated editor for active Xray JSON config.
Future<void> showFlozConfigSheet(BuildContext context, FlozController ctrl) {
  if (ctrl.activeServer?.locked == true) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Защищённый профиль. Просмотр и экспорт отключены.')),
    );
    return Future.value();
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xB303060C),
    builder: (_) => _FlozConfigSheet(ctrl: ctrl),
  );
}

class _FlozConfigSheet extends StatefulWidget {
  const _FlozConfigSheet({required this.ctrl});

  final FlozController ctrl;

  @override
  State<_FlozConfigSheet> createState() => _FlozConfigSheetState();
}

class _FlozConfigSheetState extends State<_FlozConfigSheet> {
  late String _shownJson = widget.ctrl.configForDisplay();
  late final TextEditingController _editCtrl =
      TextEditingController(text: _shownJson);
  bool _editing = false;
  bool _showLogs = false;
  bool _copied = false;
  List<String> _coreLogs = const [];
  String? _error;

  Future<void> _toggleLogs() async {
    if (_showLogs) {
      setState(() => _showLogs = false);
      return;
    }
    final logs = await NativeStatusBridge.getCoreLogs();
    if (!mounted) return;
    setState(() {
      _coreLogs = logs;
      _editing = false;
      _showLogs = true;
    });
  }

  @override
  void dispose() {
    _editCtrl.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final text = _showLogs ? _coreLogs.join('\n') : (_editing ? _editCtrl.text : _shownJson);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _startEdit() {
    setState(() {
      _editCtrl.text = _shownJson;
      _error = null;
      _editing = true;
    });
  }

  Future<void> _save() async {
    final err = await widget.ctrl.saveCustomXrayJson(_editCtrl.text);
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _shownJson = widget.ctrl.configForDisplay();
      _error = null;
      _editing = false;
    });
  }

  Future<void> _resetToAuto() async {
    await widget.ctrl.clearCustomXrayJson();
    if (!mounted) return;
    final fresh = widget.ctrl.configForDisplay();
    setState(() {
      _shownJson = fresh;
      _editCtrl.text = fresh;
      _error = null;
      _editing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final hasCustom = widget.ctrl.hasCustomXray;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: _editing ? 0.88 : 0.74,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (_, sc) => Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + bottomPad),
          child: RepaintBoundary(
            child: LiquidGlass(
              borderRadius: 28,
              enableBlur: false,
              shadow: false,
              tint: const Color(0xF00F1C2E),
              tintBottom: const Color(0xF7060C15),
              rimColor: const Color(0x48FFFFFF),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: const Color(0x3DFFFFFF),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _showLogs ? 'Лог ядра Xray' : 'Конфиг Xray',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _editing
                                  ? 'Правка JSON · проверьте синтаксис'
                                  : hasCustom
                                      ? 'Свой конфиг · активен'
                                      : 'Не публикуйте — есть ключи',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.4,
                                color: _editing
                                    ? FlozColors.mintSoft
                                    : hasCustom
                                        ? FlozColors.mint
                                        : FlozColors.amber,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      PressScale(
                        scale: 0.9,
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: const Color(0x1CFFFFFF),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0x28FFFFFF)),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: FlozColors.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!_editing) ...[
                        if (!_showLogs)
                          _HeaderPill(
                            icon: Icons.edit_outlined,
                            label: 'Правка',
                            onTap: _startEdit,
                          ),
                        if (NativeStatusBridge.isSupported)
                          _HeaderPill(
                            icon: _showLogs ? Icons.code_rounded : Icons.terminal_rounded,
                            label: _showLogs ? 'JSON' : 'Лог ядра',
                            active: _showLogs,
                            onTap: _toggleLogs,
                          ),
                        _HeaderPill(
                          icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
                          label: _copied ? 'Готово' : 'Копировать',
                          active: _copied,
                          onTap: _copy,
                        ),
                      ] else ...[
                        _HeaderPill(
                          icon: Icons.check_rounded,
                          label: 'Сохранить',
                          primary: true,
                          onTap: _save,
                        ),
                        _HeaderPill(
                          label: 'Отмена',
                          muted: true,
                          onTap: () => setState(() {
                            _error = null;
                            _editing = false;
                          }),
                        ),
                        _HeaderPill(
                          icon: Icons.copy_rounded,
                          label: _copied ? 'Готово' : 'Копировать',
                          active: _copied,
                          onTap: _copy,
                        ),
                      ],
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0x26FF6B6B),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0x55FF6B6B)),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(fontSize: 11.8, color: FlozColors.coral),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF050A12),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _editing
                              ? FlozColors.mint.withValues(alpha: 0.42)
                              : const Color(0x22FFFFFF),
                        ),
                      ),
                      child: _editing
                          ? TextField(
                              controller: _editCtrl,
                              maxLines: null,
                              expands: true,
                              autocorrect: false,
                              enableSuggestions: false,
                              keyboardType: TextInputType.multiline,
                              textAlignVertical: TextAlignVertical.top,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11.2,
                                color: FlozColors.mintSoft,
                                height: 1.48,
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            )
                          : SingleChildScrollView(
                              controller: sc,
                              child: SelectableText(
                                _showLogs
                                    ? (_coreLogs.isEmpty
                                        ? 'Лог пуст — ядро работает чисто без ошибок.'
                                        : _coreLogs.join('\n'))
                                    : _shownJson,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.0,
                                  color: FlozColors.mintSoft,
                                  height: 1.48,
                                ),
                              ),
                            ),
                    ),
                  ),
                  if (hasCustom) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Активен пользовательский JSON',
                            style: TextStyle(fontSize: 11.8, color: FlozColors.secondary),
                          ),
                        ),
                        PressScale(
                          scale: 0.94,
                          onTap: _resetToAuto,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0x1CFF6B6B),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: const Color(0x44FF6B6B)),
                            ),
                            child: const Text(
                              'Сбросить к авто',
                              style: TextStyle(
                                fontSize: 11.8,
                                fontWeight: FontWeight.w600,
                                color: FlozColors.coral,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({
    this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.primary = false,
    this.muted = false,
  });

  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool primary;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final bg = primary
        ? FlozColors.mint
        : muted
            ? const Color(0x16FFFFFF)
            : active
                ? FlozColors.mint.withValues(alpha: 0.22)
                : FlozColors.mintTint;
    final fg = primary
        ? const Color(0xFF041320)
        : muted
            ? FlozColors.secondary
            : FlozColors.mintSoft;
    final rim = primary
        ? FlozColors.mint
        : muted
            ? const Color(0x28FFFFFF)
            : FlozColors.mint.withValues(alpha: active ? 0.65 : 0.36);

    return PressScale(
      scale: 0.94,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: rim),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13.5, color: fg),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RoutesScreen extends StatefulWidget {
  const RoutesScreen({super.key, required this.ctrl});

  final FlozController ctrl;

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  final _domainCtrl = TextEditingController();

  @override
  void dispose() {
    _domainCtrl.dispose();
    super.dispose();
  }

  void _add() {
    final v = _domainCtrl.text.trim();
    if (v.isEmpty) return;
    widget.ctrl.addBypassDomain(v);
    _domainCtrl.clear();
  }

  Widget _switchRow({
    required IconData icon,
    required Color badgeColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          SquircleIcon(icon: icon, color: badgeColor),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: FlozColors.secondary,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          CupertinoSwitch(
            value: value,
            activeTrackColor: FlozColors.mint,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.ctrl.settings;
    final hasCustom = widget.ctrl.hasCustomXray;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 112),
        children: [
          const Text(
            'Правила',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 18),
          IosGroup(
            header: 'Как работает обход',
            children: [
              _switchRow(
                icon: Icons.public_off_rounded,
                badgeColor: const Color(0xFF0284C7),
                title: 'Российские сайты напрямую',
                subtitle: 'Банки, Госуслуги и магазины открываются без VPN',
                value: s.bypassRu,
                onChanged: (v) => widget.ctrl.updateSettings((x) => x.bypassRu = v),
              ),
              const Divider(indent: 57),
              _switchRow(
                icon: Icons.router_rounded,
                badgeColor: const Color(0xFF2D6F91),
                title: 'Домашняя сеть',
                subtitle: 'Роутер и устройства в Wi-Fi всегда видны',
                value: s.bypassLan,
                onChanged: (v) => widget.ctrl.updateSettings((x) => x.bypassLan = v),
              ),
              const Divider(indent: 57),
              _switchRow(
                icon: Icons.block_rounded,
                badgeColor: const Color(0xFFAE434C),
                title: 'Блокировка рекламы',
                subtitle: 'Меньше баннеров и всплывающих окон',
                value: s.blockAds,
                onChanged: (v) => widget.ctrl.updateSettings((x) => x.blockAds = v),
              ),
              const Divider(indent: 57),
              _switchRow(
                icon: Icons.lock_rounded,
                badgeColor: const Color(0xFF4F5D8C),
                title: 'Защита DNS',
                subtitle: 'Скрывает от провайдера, какие сайты вы открываете',
                value: s.dohEnabled,
                onChanged: (v) => widget.ctrl.updateSettings((x) => x.dohEnabled = v),
              ),
              const Divider(indent: 57),
              _switchRow(
                icon: Icons.bolt_rounded,
                badgeColor: const Color(0xFF0EA5E9),
                title: 'Быстрое открытие сайтов',
                subtitle: 'Мгновенно подключается и стабильно держит связь',
                value: s.tcpFastOpen,
                onChanged: (v) => widget.ctrl.updateSettings((x) => x.tcpFastOpen = v),
              ),
              if (!NativeStatusBridge.isIOS) const Divider(indent: 57),
              if (!NativeStatusBridge.isIOS) _switchRow(
                icon: Icons.layers_rounded,
                badgeColor: const Color(0xFFB57C28),
                title: 'Защита всех приложений',
                subtitle: 'Весь интернет на телефоне идёт через Nori',
                value: s.tunMode,
                onChanged: (v) => widget.ctrl.updateSettings((x) => x.tunMode = v),
              ),
              const Divider(indent: 57),
              _switchRow(
                icon: Icons.speed_rounded,
                badgeColor: const Color(0xFF0891B2),
                title: 'Анти-лаги HTTP/3 (QUIC)',
                subtitle: 'Для TCP-нод отключает UDP/443 (YouTube и Chrome быстрее); на Hysteria2 остаётся нативный QUIC',
                value: s.blockQuic,
                onChanged: (v) => widget.ctrl.updateSettings((x) => x.blockQuic = v),
              ),
              const Divider(indent: 57),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        SquircleIcon(
                          icon: Icons.grain_rounded,
                          color: Color(0xFF0369A1),
                        ),
                        SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Фрагментация TLS (Анти-DPI)',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Дробит ClientHello для обхода DPI (только TCP/TLS/REALITY)',
                                style: TextStyle(fontSize: 12, color: FlozColors.secondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final opt in const [
                          ('off', 'Выкл'),
                          ('soft', 'Мягкая'),
                          ('strong', 'Сильная'),
                        ]) ...[
                          Expanded(
                            child: PressScale(
                              scale: 0.96,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.ctrl.updateSettings((x) => x.fragmentMode = opt.$1);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOutCubic,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(11),
                                  color: s.fragmentMode == opt.$1
                                      ? FlozColors.mint.withValues(alpha: 0.22)
                                      : const Color(0x12FFFFFF),
                                  border: Border.all(
                                    color: s.fragmentMode == opt.$1
                                        ? FlozColors.mint.withValues(alpha: 0.55)
                                        : const Color(0x1EFFFFFF),
                                    width: s.fragmentMode == opt.$1 ? 1.0 : 0.7,
                                  ),
                                ),
                                child: Text(
                                  opt.$2,
                                  style: TextStyle(
                                    fontSize: 12.6,
                                    fontWeight: s.fragmentMode == opt.$1
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: s.fragmentMode == opt.$1
                                        ? FlozColors.mintSoft
                                        : FlozColors.secondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (opt.$1 != 'strong') const SizedBox(width: 7),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(indent: 57),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        SquircleIcon(
                          icon: Icons.fingerprint_rounded,
                          color: Color(0xFF0E7490),
                        ),
                        SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Маскировка TLS (uTLS)',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Имитирует браузер при рукопожатии против блокировок ТСПУ',
                                style: TextStyle(fontSize: 12, color: FlozColors.secondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final opt in const [
                          ('auto', 'Авто'),
                          ('randomized', 'Случайный'),
                          ('chrome', 'Chrome'),
                          ('firefox', 'Firefox'),
                          ('safari', 'Safari'),
                        ]) ...[
                          Expanded(
                            child: PressScale(
                              scale: 0.96,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.ctrl.updateSettings((x) => x.tlsFingerprint = opt.$1);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOutCubic,
                                padding: const EdgeInsets.symmetric(vertical: 7.5),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  color: s.tlsFingerprint == opt.$1
                                      ? FlozColors.mint.withValues(alpha: 0.22)
                                      : const Color(0x12FFFFFF),
                                  border: Border.all(
                                    color: s.tlsFingerprint == opt.$1
                                        ? FlozColors.mint.withValues(alpha: 0.55)
                                        : const Color(0x1EFFFFFF),
                                    width: s.tlsFingerprint == opt.$1 ? 1.0 : 0.7,
                                  ),
                                ),
                                child: Text(
                                  opt.$2,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.4,
                                    fontWeight: s.tlsFingerprint == opt.$1
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: s.tlsFingerprint == opt.$1
                                        ? FlozColors.mintSoft
                                        : FlozColors.secondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (opt.$1 != 'safari') const SizedBox(width: 5),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (!NativeStatusBridge.isIOS) const Divider(indent: 57),
              if (!NativeStatusBridge.isIOS) PressScale(
                scale: 0.985,
                onTap: () => _showSplitTunnelSheet(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(
                    children: [
                      const SquircleIcon(
                        icon: Icons.apps_rounded,
                        color: Color(0xFF2A5B84),
                      ),
                      const SizedBox(width: 13),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Исключить приложения',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Банки, Mir Pay и Госуслуги пойдут напрямую',
                              style: TextStyle(
                                fontSize: 12,
                                color: FlozColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (s.disallowedApps.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: FlozColors.mintTint,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${s.disallowedApps.length}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: FlozColors.mintSoft,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      const Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          IosGroup(
            header: 'Сайты напрямую',
            footer: hasCustom
                ? 'Сейчас активен свой Xray JSON — правила выше и список ниже не применяются, пока вы не сбросите его.'
                : 'Изменения применяются сразу. Для сайтов вроде 2ip.ru добавляйте также 2ip.io / 2ip.me, если проверка идёт через них.',
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _domainCtrl,
                            onSubmitted: (_) => _add(),
                            decoration: const InputDecoration(
                              hintText: 'Например, avito.ru',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PressScale(
                          scale: 0.92,
                          onTap: _add,
                          child: SizedBox(
                            height: 46,
                            child: FilledButton(
                              onPressed: _add,
                              child: const Text('Добавить'),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: s.bypassDomains.map((d) {
                        return Container(
                          padding: const EdgeInsets.fromLTRB(11, 6, 7, 6),
                          decoration: BoxDecoration(
                            color: FlozColors.cardElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: FlozColors.hairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(d, style: const TextStyle(fontSize: 13)),
                              const SizedBox(width: 5),
                              GestureDetector(
                                onTap: () => widget.ctrl.removeBypassDomain(d),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: FlozColors.tertiary,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          IosGroup(
            children: [
              PressScale(
                scale: 0.985,
                onTap: () => showFlozConfigSheet(context, widget.ctrl),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      const SquircleIcon(
                        icon: Icons.data_object_rounded,
                        color: Color(0xFF162538),
                        iconColor: FlozColors.mint,
                      ),
                      const SizedBox(width: 13),
                      const Expanded(
                        child: Text(
                          'Технический конфиг (для опытных)',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                        ),
                      ),
                      if (hasCustom) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: FlozColors.mintTint,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: FlozColors.mint.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Text(
                            'Свой',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: FlozColors.mintSoft,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      const Icon(Icons.chevron_right_rounded, color: FlozColors.tertiary),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showSplitTunnelSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xB303060C),
      builder: (_) => _SplitTunnelSheet(ctrl: widget.ctrl),
    );
  }
}

class _SplitTunnelSheet extends StatefulWidget {
  const _SplitTunnelSheet({required this.ctrl});

  final FlozController ctrl;

  @override
  State<_SplitTunnelSheet> createState() => _SplitTunnelSheetState();
}

class _SplitTunnelSheetState extends State<_SplitTunnelSheet> {
  final _searchCtrl = TextEditingController();
  late final Set<String> _selected = Set<String>.from(widget.ctrl.settings.disallowedApps);
  List<Map<String, String>> _apps = const [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final list = await NativeStatusBridge.getInstalledApps();
    if (!mounted) return;
    setState(() {
      _apps = list;
      _loading = false;
    });
  }

  void _save() {
    final next = _selected.toList()..sort();
    widget.ctrl.updateSettings((x) => x.disallowedApps = next);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final q = _query.trim().toLowerCase();
    final filtered = _apps.where((a) {
      if (q.isEmpty) return true;
      return a['name']!.toLowerCase().contains(q) ||
          a['packageName']!.toLowerCase().contains(q);
    }).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, sc) => Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + bottomPad),
          child: RepaintBoundary(
            child: LiquidGlass(
              borderRadius: 32,
              enableBlur: false,
              shadow: false,
              tint: const Color(0xF0112035),
              tintBottom: const Color(0xF707101C),
              rimColor: const Color(0x48FFFFFF),
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: const Color(0x3DFFFFFF),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Исключить приложения',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Выбранные идут мимо VPN · ${_selected.length}',
                              style: const TextStyle(fontSize: 12, color: FlozColors.secondary),
                            ),
                          ],
                        ),
                      ),
                      if (_selected.isNotEmpty) ...[
                        PressScale(
                          scale: 0.94,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(_selected.clear);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: const Color(0x16FFFFFF),
                              border: Border.all(color: const Color(0x28FFFFFF), width: 0.8),
                            ),
                            child: const Text(
                              'Сброс',
                              style: TextStyle(
                                fontSize: 12.8,
                                fontWeight: FontWeight.w600,
                                color: FlozColors.secondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      PressScale(
                        scale: 0.94,
                        onTap: _save,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
                            ),
                          ),
                          child: const Text(
                            'Готово',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Поиск приложения или пакета...',
                      prefixIcon: Icon(Icons.search_rounded, size: 19),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _loading
                        ? const Center(child: CupertinoActivityIndicator(radius: 12))
                        : filtered.isEmpty
                            ? const Center(
                                child: Text(
                                  'Приложения не найдены',
                                  style: TextStyle(color: FlozColors.secondary),
                                ),
                              )
                            : ListView.separated(
                                controller: sc,
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    const Divider(color: Color(0x14FFFFFF), height: 1),
                                itemBuilder: (_, i) {
                                  final app = filtered[i];
                                  final pkg = app['packageName']!;
                                  final checked = _selected.contains(pkg);
                                  void toggle() {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      if (checked) {
                                        _selected.remove(pkg);
                                      } else {
                                        _selected.add(pkg);
                                      }
                                    });
                                  }
                                  return PressScale(
                                    scale: 0.985,
                                    onTap: toggle,
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      curve: Curves.easeOutCubic,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        color: checked
                                            ? FlozColors.mint.withValues(alpha: 0.11)
                                            : Colors.transparent,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  app['name']!,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 14.5,
                                                    fontWeight: checked
                                                        ? FontWeight.w600
                                                        : FontWeight.w500,
                                                    color: FlozColors.ink,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  pkg,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11.2,
                                                    color: FlozColors.tertiary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          _AppleCheckCircle(checked: checked),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// Apple iOS 26 style circular animated checkmark for multi-select lists.
class _AppleCheckCircle extends StatelessWidget {
  const _AppleCheckCircle({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: checked
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF7DD3FC),
                  FlozColors.mint,
                  Color(0xFF0284C7),
                ],
              )
            : null,
        color: checked ? null : const Color(0x0DFFFFFF),
        border: Border.all(
          color: checked ? const Color(0x88BAE6FD) : const Color(0x42FFFFFF),
          width: checked ? 1.1 : 1.5,
        ),
        boxShadow: checked
            ? [
                BoxShadow(
                  color: FlozColors.mint.withValues(alpha: 0.38),
                  blurRadius: 10,
                  spreadRadius: -1,
                ),
              ]
            : null,
      ),
      alignment: Alignment.center,
      child: AnimatedScale(
        scale: checked ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 210),
        curve: checked ? Curves.easeOutBack : Curves.easeInCubic,
        child: const Icon(
          Icons.check_rounded,
          size: 15,
          color: Color(0xFF041320),
          weight: 800,
        ),
      ),
    );
  }
}
