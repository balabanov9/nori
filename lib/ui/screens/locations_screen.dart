import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/floz_models.dart';
import '../../services/error_reporter.dart';
import '../../services/nori_crypto_link.dart';
import '../widgets/nori_crypto_sheet.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../widgets/apple_glass_dialog.dart';
import '../widgets/floz_logo.dart';
import '../widgets/ios_group.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/press_scale.dart';

/// Detached floating Apple iOS 26 Liquid Glass subscription import sheet.
Widget buildFlozImportSheetBody(
  BuildContext ctx,
  FlozController ctrl,
  TextEditingController linkCtrl,
  TextEditingController nameCtrl,
  String stage,
  String resultText,
  Future<void> Function() submit,
) {
  final devMode = ErrorReportService.instance.devModeEnabled;
  return Padding(
    padding: EdgeInsets.fromLTRB(
      12,
      12,
      12,
      MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.viewPaddingOf(ctx).bottom + 16,
    ),
    child: LiquidGlass(
      borderRadius: 30,
      enableBlur: false,
      blur: 14,
      emeraldGlow: true,
      tint: const Color(0xEE112035),
      tintBottom: const Color(0xF6070D17),
      rimColor: const Color(0x5AFFFFFF),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutBack,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(anim),
            child: child,
          ),
        ),
        child: stage == 'loading'
            ? const SizedBox(
                key: ValueKey('loading'),
                height: 200,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 46,
                        height: 46,
                        child: CircularProgressIndicator(
                          strokeWidth: 3.2,
                          color: FlozColors.mint,
                          backgroundColor: Color(0x1FFFFFFF),
                        ),
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Импортируем...',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Проверяем серверы и скорость ответа',
                        style: TextStyle(
                          fontSize: 13,
                          color: FlozColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : stage == 'done'
                ? SizedBox(
                    key: const ValueKey('done'),
                    height: 200,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 62,
                            height: 62,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: FlozColors.mint.withValues(alpha: 0.16),
                              border: Border.all(
                                color: FlozColors.mint,
                                width: 1.6,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: FlozColors.mint.withValues(alpha: 0.35),
                                  blurRadius: 24,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: FlozColors.mint,
                              size: 34,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Подписка добавлена',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            resultText,
                            style: const TextStyle(
                              fontSize: 13,
                              color: FlozColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    key: const ValueKey('form'),
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 18),
                          decoration: BoxDecoration(
                            color: const Color(0x40FFFFFF),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const FlozLogoMark(size: 24),
                          const SizedBox(width: 11),
                          const Expanded(
                            child: Text(
                              'Добавить подписку или ключ',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                          PressScale(
                            scale: 0.92,
                            onTap: () async {
                              final data = await Clipboard.getData(Clipboard.kTextPlain);
                              if (data?.text != null) linkCtrl.text = data!.text!;
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: FlozColors.mint.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: FlozColors.mint.withValues(alpha: 0.30),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.content_paste_rounded,
                                    size: 15,
                                    color: FlozColors.mintSoft,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'Вставить',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: FlozColors.mintSoft,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        devMode
                            ? 'Вставьте ссылку на подписку, ключ VPN, ссылку Nori или Xray JSON.'
                            : 'Вставьте ссылку на подписку, ключ VPN или ссылку Nori.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: FlozColors.secondary,
                          height: 1.38,
                        ),
                      ),
                      if (stage == 'error') ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: FlozColors.coral.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: FlozColors.coral.withValues(alpha: 0.32),
                            ),
                          ),
                          child: Text(
                            resultText,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: FlozColors.coral,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      LiquidGlass(
                        borderRadius: 15,
                        blur: 14,
                        shadow: false,
                        tint: const Color(0x1EFFFFFF),
                        tintBottom: const Color(0x0AFFFFFF),
                        rimColor: const Color(0x34FFFFFF),
                        child: TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            filled: false,
                            hintText: 'Название (например, Основная)',
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      LiquidGlass(
                        borderRadius: 15,
                        blur: 14,
                        shadow: false,
                        tint: const Color(0x1EFFFFFF),
                        tintBottom: const Color(0x0AFFFFFF),
                        rimColor: const Color(0x34FFFFFF),
                        child: TextField(
                          controller: linkCtrl,
                          maxLines: devMode ? 4 : 2,
                          minLines: 1,
                          decoration: InputDecoration(
                            filled: false,
                            hintText: devMode
                                ? 'Ссылка https://..., ключ или Xray JSON'
                                : 'https://, vless://, nori://…',
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      PressScale(
                        scale: 0.97,
                        onTap: submit,
                        child: SizedBox(
                          width: double.infinity,
                          height: 49,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0xFF0284C7),
                                  FlozColors.mint,
                                  Color(0xFF7DD3FC),
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: FlozColors.mint.withValues(alpha: 0.34),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Text(
                                'Добавить',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF041320),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    ),
  );
}

Future<void> showFlozImportSheet(BuildContext context, FlozController ctrl) {
  final linkCtrl = TextEditingController();
  final nameCtrl = TextEditingController();
  String stage = 'form';
  String resultText = '';

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x99030605),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> submit() async {
            final input = linkCtrl.text.trim();
            if (NoriCryptoLink.isNoriUri(input)) {
              final name = nameCtrl.text;
              Navigator.of(ctx).pop();
              await handleNoriDeepLink(context, ctrl, input, customName: name);
              return;
            }
            setSheetState(() => stage = 'loading');
            await Future<void>.delayed(const Duration(milliseconds: 350));
            final msg = await ctrl.importInput(
              input,
              customName: nameCtrl.text,
              allowCustomKeys: ErrorReportService.instance.devModeEnabled,
            );
            final ok = msg.startsWith('Импортировано') || msg.startsWith('Добавлено');
            if (!ctx.mounted) return;
            setSheetState(() {
              stage = ok ? 'done' : 'error';
              resultText = msg;
            });
            if (ok) {
              await Future<void>.delayed(const Duration(milliseconds: 1100));
              if (ctx.mounted) Navigator.of(ctx).pop();
            }
          }

          return buildFlozImportSheetBody(
            ctx,
            ctrl,
            linkCtrl,
            nameCtrl,
            stage,
            resultText,
            submit,
          );
        },
      );
    },
  );
}

class LocationsScreen extends StatefulWidget {
  const LocationsScreen({super.key, required this.ctrl});

  final FlozController ctrl;

  @override
  State<LocationsScreen> createState() => _LocationsScreenState();
}

class _LocationsScreenState extends State<LocationsScreen> {
  String _query = '';
  bool _sortByPing = false;
  bool _byName = false;
  bool _favorites = false;
  bool _responsive = false;
  ProxyProtocol? _protocol;

  Widget _chip(String label, IconData icon, bool active, VoidCallback action) {
    final color = active ? FlozColors.mintSoft : FlozColors.secondary;
    return Semantics(
      button: true, selected: active,
      child: PressScale(
        scale: 0.94,
        onTap: () => setState(action),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.only(right: 7, top: 4, bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0x3038BDF8) : const Color(0x11FFFFFF),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: active ? const Color(0x8038BDF8) : const Color(0x25FFFFFF)),
          ),
          child: Row(children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final scopedServers = widget.ctrl.visibleServers;
    final protocols = scopedServers.where((s) => !s.locked).map((s) => s.protocol).toSet();
    final selectedProtocol = protocols.contains(_protocol) ? _protocol : null;
    final filtered = scopedServers.where((s) {
      if (_favorites && !s.favorite) return false;
      if (_responsive && (s.pingMs ?? 0) <= 0) return false;
      if (selectedProtocol != null && (s.locked || s.protocol != selectedProtocol)) return false;
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.country.toLowerCase().contains(q);
    }).toList();
    if (_byName) {
      filtered.sort((a,b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
    } else if (_sortByPing) {
      filtered.sort((a, b) {
        final ap = (a.pingMs != null && a.pingMs! > 0) ? a.pingMs! : 999999;
        final bp = (b.pingMs != null && b.pingMs! > 0) ? b.pingMs! : 999999;
        return ap.compareTo(bp);
      });
    }

    final sub = widget.ctrl.primarySub;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Локации',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const Spacer(),
                      PressScale(
                        scale: 0.90,
                        onTap: widget.ctrl.isPingingAll
                            ? widget.ctrl.cancelPingAll
                            : widget.ctrl.pingAll,
                        child: widget.ctrl.isPingingAll
                            ? Container(
                                margin: const EdgeInsets.only(right: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: FlozColors.mint.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: FlozColors.mint.withValues(alpha: 0.42),
                                    width: 0.85,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const CupertinoActivityIndicator(
                                      radius: 7.5,
                                      color: FlozColors.mintSoft,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      widget.ctrl.pingTotal > 0
                                          ? '${widget.ctrl.pingCompleted}/${widget.ctrl.pingTotal}'
                                          : 'Пинг…',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: FlozColors.mintSoft,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                      color: FlozColors.secondary,
                                    ),
                                  ],
                                ),
                              )
                            : const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.speed_rounded, color: FlozColors.mintSoft),
                              ),
                      ),
                      PressScale(
                        scale: 0.88,
                        onTap: () => showFlozImportSheet(context, widget.ctrl),
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.add_circle_outline_rounded,
                              color: FlozColors.mint),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LiquidGlass(
                    borderRadius: 15,
                    shadow: false,
                    tint: const Color(0x1E152236),
                    tintBottom: const Color(0x12121A17),
                    rimColor: const Color(0x30FFFFFF),
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      style: const TextStyle(color: FlozColors.ink, fontSize: 15),
                      decoration: const InputDecoration(
                        filled: false,
                        hintText: 'Поиск страны или города',
                        hintStyle: TextStyle(color: FlozColors.tertiary, fontSize: 14.5),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: FlozColors.secondary,
                          size: 20,
                        ),
                        border: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  if (sub != null) ...[
                    const SizedBox(height: 16),
                    _SubscriptionCard(sub: sub, ctrl: widget.ctrl),
                  ],
                  if (scopedServers.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        _chip('Избранное', Icons.star_rounded, _favorites, () => _favorites = !_favorites),
                        _chip('С пингом', Icons.network_check_rounded, _responsive, () => _responsive = !_responsive),
                        _chip('А–Я', Icons.sort_by_alpha_rounded, _byName, () {
                          _byName = !_byName;
                          _sortByPing = false;
                        }),
                        if (protocols.length > 1)
                          for (final p in protocols)
                            _chip(p.label, Icons.layers_outlined, selectedProtocol == p,
                                () => _protocol = selectedProtocol == p ? null : p),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (scopedServers.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              sub == null ? 'ЛИЧНЫЕ КОНФИГИ · ${filtered.length}' : 'ДОСТУПНЫЕ СЕРВЕРЫ · ${filtered.length}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.6,
                                color: FlozColors.secondary,
                              ),
                            ),
                          ),
                          PressScale(
                            scale: 0.92,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() { _byName = false; _sortByPing = !_sortByPing; });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: _sortByPing
                                    ? FlozColors.mint.withValues(alpha: 0.20)
                                    : const Color(0x14FFFFFF),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: _sortByPing
                                      ? FlozColors.mint.withValues(alpha: 0.50)
                                      : const Color(0x28FFFFFF),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.swap_vert_rounded,
                                    size: 13.5,
                                    color: _sortByPing ? FlozColors.mintSoft : FlozColors.secondary,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    'По пингу',
                                    style: TextStyle(
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w600,
                                      color: _sortByPing ? FlozColors.mintSoft : FlozColors.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (sub == null) const SizedBox(width: 6),
                          if (sub == null)
                            PressScale(
                              scale: 0.92,
                              onTap: () async {
                                final ok = await showFlozAppleDialog<bool>(
                                  context: context,
                                  title: 'Удалить личные конфиги?',
                                  message:
                                      'Личные конфиги (${scopedServers.length}) будут удалены. Подписки сохранятся.',
                                  secondaryLabel: 'Отмена',
                                  secondaryValue: false,
                                  primaryLabel: 'Удалить',
                                  primaryValue: true,
                                  primaryDestructive: true,
                                );
                                if (ok == true) {
                                  await widget.ctrl.clearPersonalProfiles();
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0x1AFF6B6B),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: const Color(0x38FF6B6B)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.delete_outline_rounded, size: 13.5, color: FlozColors.coral),
                                    SizedBox(width: 4),
                                    Text(
                                      'Очистить',
                                      style: TextStyle(
                                        fontSize: 11.2,
                                        fontWeight: FontWeight.w600,
                                        color: FlozColors.coral,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (widget.ctrl.servers.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 112),
              sliver: SliverToBoxAdapter(
                child: LiquidGlass(
                  borderRadius: 24,
                  emeraldGlow: true,
                  tint: const Color(0x22162A44),
                  tintBottom: const Color(0x120E1713),
                  rimColor: const Color(0x3EFFFFFF),
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                  child: Column(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: FlozColors.mint.withValues(alpha: 0.14),
                          border: Border.all(
                            color: FlozColors.mint.withValues(alpha: 0.34),
                          ),
                        ),
                        child: const Icon(
                          Icons.public_rounded,
                          color: FlozColors.mintSoft,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Локаций пока нет',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Вставьте ссылку подписки (https://) от вашего провайдера',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: FlozColors.secondary,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 16),
                      PressScale(
                        scale: 0.96,
                        onTap: () => showFlozImportSheet(context, widget.ctrl),
                        child: SizedBox(
                          height: 44,
                          child: FilledButton.icon(
                            onPressed: () => showFlozImportSheet(context, widget.ctrl),
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: const Text('Добавить подписку'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 112),
              sliver: SliverToBoxAdapter(
                child: LiquidGlass(
                  borderRadius: 22,
                  shadow: false,
                  tint: const Color(0x1E152236),
                  tintBottom: const Color(0x12121A17),
                  rimColor: const Color(0x36FFFFFF),
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: Text(
                      _responsive ? 'Нет ответов. Нажмите спидометр, чтобы проверить пинг.'
                          : _favorites ? 'Нет совпадений. Добавьте сервер в избранное кнопкой ★.'
                          : 'Ничего не найдено',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: FlozColors.secondary),
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 112),
              sliver: SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (ctx, i) {
                  final node = filtered[i];
                  final isFirst = i == 0;
                  final isLast = i == filtered.length - 1;
                  final selected = node.id == widget.ctrl.activeServer?.id;
                  return _LocationSliverRow(
                    node: node,
                    isFirst: isFirst,
                    isLast: isLast,
                    selected: selected,
                    pinging: widget.ctrl.isPingingNode(node.id),
                    onTap: () => widget.ctrl.selectServer(node.id),
                    onFavorite: () => widget.ctrl.toggleFavorite(node),
                    onPing: () => widget.ctrl.pingOne(node),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _SubscriptionCard extends StatefulWidget {
  const _SubscriptionCard({required this.sub, required this.ctrl});

  final SubscriptionInfo sub;
  final FlozController ctrl;

  @override
  State<_SubscriptionCard> createState() => _SubscriptionCardState();
}

class _SubscriptionCardState extends State<_SubscriptionCard>
    with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  String _state = 'idle'; // idle | loading | done
  String _statusLabel = '';

  @override
  void dispose() {
    _spin.dispose();
    _shimmer.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    if (_state == 'loading') return;
    HapticFeedback.lightImpact();
    setState(() {
      _state = 'loading';
      _statusLabel = 'Обновляем подписку...';
    });
    _spin.repeat();
    _shimmer.repeat();

    String msg = '';
    try {
      // Keep minimum smooth turn so the iPhone-like refresh feels deliberate
      final results = await Future.wait([
        widget.ctrl.refreshSubscription(widget.sub),
        Future<void>.delayed(const Duration(milliseconds: 780)),
      ]);
      msg = results.first as String;
    } catch (_) {}

    if (!mounted) return;
    _spin.stop();
    _spin.reset();
    _shimmer.stop();
    _shimmer.reset();
    HapticFeedback.selectionClick();
    setState(() {
      _state = 'done';
      _statusLabel = widget.sub.isDemo ? 'Демо · добавьте ссылку' : 'Обновлено только что';
    });

    if (msg.isNotEmpty && !widget.sub.isDemo && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
    await Future<void>.delayed(const Duration(milliseconds: 1650));
    if (mounted) {
      setState(() => _state = 'idle');
    }
  }

  Future<void> _confirmDelete() async {
    final sub = widget.sub;
    final confirmed = await showFlozAppleDialog<bool>(
      context: context,
      title: 'Удалить подписку?',
      message:
          '«${sub.name}» и её локации (${sub.count}) будут удалены с устройства.',
      secondaryLabel: 'Отмена',
      secondaryValue: false,
      primaryLabel: 'Удалить',
      primaryValue: true,
      primaryDestructive: true,
    );
    if (confirmed == true && mounted) {
      await widget.ctrl.deleteSubscription(sub);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Подписка «${sub.name}» удалена')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = widget.sub;
    final subLine = _state == 'idle'
        ? '${sub.count} локаций · ${sub.isDemo ? 'демо-подписка' : 'активна'}'
        : _statusLabel;

    return Stack(
      children: [
        LiquidGlass(
          borderRadius: 22,
          blur: 22,
          emeraldGlow: true,
          tint: _state == 'done'
              ? const Color(0x34142E4C)
              : const Color(0x2A122844),
          tintBottom: const Color(0x160E1B16),
          rimColor: _state == 'done'
              ? FlozColors.mint.withValues(alpha: 0.62)
              : FlozColors.mintSoft.withValues(alpha: 0.36),
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SquircleIcon(
                    icon: Icons.bolt_rounded,
                    color: FlozColors.mint,
                    iconColor: Color(0xFF041320),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sub.locked ? '🔒 ${sub.name}' : sub.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: Text(
                            subLine,
                            key: ValueKey(subLine),
                            style: TextStyle(
                              fontSize: 12,
                              color: _state == 'done'
                                  ? FlozColors.mintSoft
                                  : FlozColors.secondary,
                              fontWeight: _state == 'done'
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  PressScale(
                    scale: 0.84,
                    onTap: _onRefresh,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _state == 'done'
                            ? FlozColors.mint.withValues(alpha: 0.22)
                            : const Color(0x14FFFFFF),
                        border: Border.all(
                          color: _state == 'done'
                              ? FlozColors.mint.withValues(alpha: 0.55)
                              : const Color(0x22FFFFFF),
                          width: 0.8,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        switchInCurve: Curves.easeOutBack,
                        transitionBuilder: (child, anim) => ScaleTransition(
                          scale: anim,
                          child: FadeTransition(opacity: anim, child: child),
                        ),
                        child: _state == 'done'
                            ? const Icon(
                                Icons.check_rounded,
                                key: ValueKey('chk'),
                                size: 18,
                                color: FlozColors.mint,
                              )
                            : RotationTransition(
                                key: const ValueKey('rot'),
                                turns: _spin,
                                child: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                  color: FlozColors.mintSoft,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  PressScale(
                    scale: 0.84,
                    onTap: _confirmDelete,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0x1AFF6B6B),
                        border: Border.all(
                          color: const Color(0x38FF6B6B),
                          width: 0.8,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        size: 17.5,
                        color: FlozColors.coral,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (sub.totalBytes > 0) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: sub.usageRatio),
                    duration: const Duration(milliseconds: 520),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 5,
                      backgroundColor: const Color(0x18FFFFFF),
                      color: sub.usageRatio >= 0.95
                          ? FlozColors.coral
                          : sub.usageRatio >= 0.80
                              ? FlozColors.amber
                              : FlozColors.mint,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        sub.usedBytes >= sub.totalBytes
                            ? 'Квота исчерпана (${SubscriptionInfo.formatBytes(sub.usedBytes)} / ${SubscriptionInfo.formatBytes(sub.totalBytes)})'
                            : 'Квота: ${SubscriptionInfo.formatBytes(sub.usedBytes)} / ${SubscriptionInfo.formatBytes(sub.totalBytes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.4,
                          color: sub.usedBytes >= sub.totalBytes
                              ? FlozColors.coral
                              : FlozColors.secondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (sub.expireAt != null)
                      Text(
                        'до ${sub.expireAt!.day.toString().padLeft(2, '0')}.${sub.expireAt!.month.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          fontSize: 11.4,
                          color: FlozColors.mintSoft,
                        ),
                      ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: FlozColors.mintTint,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: FlozColors.mint.withValues(alpha: 0.32),
                        ),
                      ),
                      child: const Text(
                        'Безлимит',
                        style: TextStyle(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w600,
                          color: FlozColors.mintSoft,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        sub.usedBytes > 0
                            ? 'Потрачено ${SubscriptionInfo.formatBytes(sub.usedBytes)}'
                            : 'Квота не ограничена',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.4,
                          color: FlozColors.secondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (sub.expireAt != null)
                      Text(
                        'до ${sub.expireAt!.day.toString().padLeft(2, '0')}.${sub.expireAt!.month.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          fontSize: 11.4,
                          color: FlozColors.mintSoft,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        // Subtle sweeping liquid light sheen across the card while refreshing
        if (_state == 'loading')
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: AnimatedBuilder(
                  animation: _shimmer,
                  builder: (_, _) => FractionallySizedBox(
                    widthFactor: 0.45,
                    alignment: Alignment(-1.8 + _shimmer.value * 3.6, 0),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0x0038BDF8),
                            Color(0x28BAE6FD),
                            Color(0x0038BDF8),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LocationSliverRow extends StatelessWidget {
  const _LocationSliverRow({
    required this.node,
    required this.isFirst,
    required this.isLast,
    required this.selected,
    required this.pinging,
    required this.onTap,
    required this.onPing,
    required this.onFavorite,
  });

  final ServerNode node;
  final bool isFirst;
  final bool isLast;
  final bool selected;
  final bool pinging;
  final VoidCallback onTap;
  final VoidCallback onPing;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(22) : Radius.zero,
      bottom: isLast ? const Radius.circular(22) : Radius.zero,
    );
    const rim = BorderSide(color: Color(0x2EFFFFFF), width: 0.85);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: selected ? const Color(0x2438BDF8) : const Color(0xCC0D1726),
          border: Border(
            top: isFirst ? rim : BorderSide.none,
            left: rim,
            right: rim,
            bottom: isLast ? rim : BorderSide.none,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isFirst)
              const Padding(
                padding: EdgeInsets.only(left: 66),
                child: Divider(height: 0.6, thickness: 0.6, color: Color(0x16FFFFFF)),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  CountrySquircle(code: node.country, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      node.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if(node.locked) const Icon(Icons.lock_rounded,size:15,color:FlozColors.mintSoft),
                  IconButton(
                    tooltip: node.favorite ? 'Убрать из избранного' : 'В избранное',
                    onPressed: onFavorite,
                    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                    icon: Icon(node.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                        size: 21, color: node.favorite ? FlozColors.mintSoft : FlozColors.tertiary),
                  ),
                  GestureDetector(
                    onTap: onPing,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: pinging
                          ? const SizedBox(
                              width: 44,
                              child: Center(
                                child: CupertinoActivityIndicator(radius: 7.5),
                              ),
                            )
                          : LatencyLabel(pingMs: node.pingMs),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 21,
                    color: selected ? FlozColors.mint : FlozColors.tertiary,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
