import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/floz_models.dart';
import '../../services/native_status_bridge.dart';
import '../../state/floz_controller.dart';
import '../../theme/festive_season.dart';
import '../../theme/floz_theme.dart';
import '../widgets/connect_orb.dart';
import '../widgets/empty_home_view.dart';
import '../widgets/floz_logo.dart';
import '../widgets/ios_group.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/press_scale.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.ctrl,
    required this.onOpenLocations,
    required this.onOpenChecks,
    required this.onOpenImport,
  });

  final FlozController ctrl;
  final VoidCallback onOpenLocations;
  final VoidCallback onOpenChecks;
  final VoidCallback onOpenImport;

  Color _dotColor(String id) {
    final r = ctrl.serviceResults.firstWhere(
      (e) => e.target.id == id,
      orElse: () => ctrl.serviceResults.first,
    );
    switch (r.state) {
      case ProbeState.ok:
        return FlozColors.mint;
      case ProbeState.slow:
        return FlozColors.amber;
      case ProbeState.blocked:
        return FlozColors.coral;
      case ProbeState.checking:
        return FlozColors.mintSoft;
      case ProbeState.idle:
        return FlozColors.tertiary;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ctrl.servers.isEmpty) {
      return EmptyHomeView(onOpenImport: onOpenImport);
    }

    final node = ctrl.activeServer;
    final personal = ctrl.personalProfiles;
    final index = personal.indexWhere((s) => s.id == node?.id);
    final sub = ctrl.primarySub;
    void step(int direction) {
      final next = (index + direction) % personal.length;
      if (next != index) ctrl.selectServer(personal[next].id);
    }
    final isOn = ctrl.status == TunnelStatus.connected;
    final isBusy = ctrl.status == TunnelStatus.connecting;

    final statusText = isOn
        ? (ctrl.xrayStatus.isReady || (node != null && !node.isDemo)
            ? 'Защита включена'
            : 'Подключено · демо-режим')
        : isBusy
            ? 'Подключаемся...'
            : 'Не подключено';
    final statusColor = isOn
        ? FlozColors.mint
        : isBusy
            ? FlozColors.mintSoft
            : FlozColors.secondary;

    final modeIndex = RoutingMode.values.indexOf(ctrl.routingMode);
    final showAutoTag = ctrl.settings.autoPickFastest && ctrl.visibleServers.length > 1;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 102),
        child: Column(
          children: [
            Row(
              children: [
                const FlozWordmark(fontSize: 21),
                if (FestiveSeason.isDecember()) ...[
                  const SizedBox(width: 8),
                  LiquidGlass(
                    borderRadius: 999,
                    blur: 16,
                    tint: const Color(0x2838BDF8),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.ac_unit_rounded,
                          size: 13,
                          color: Color(0xFF7DD3FC),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'С Новым годом',
                          style: TextStyle(
                            color: Color(0xFFDCF2FF),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Spacer(),
                PressScale(
                  scale: 0.90,
                  onTap: onOpenImport,
                  child: const LiquidGlass(
                    borderRadius: 14,
                    blur: 18,
                    tint: Color(0x22FFFFFF),
                    tintBottom: Color(0x0DFFFFFF),
                    rimColor: Color(0x48FFFFFF),
                    shadow: false,
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.add_rounded,
                      size: 21,
                      color: FlozColors.mintSoft,
                    ),
                  ),
                ),
              ],
            ),

            if (sub == null && index >= 0) ...[
              const SizedBox(height: 10),
              LiquidGlass(
                borderRadius: 24, shadow: false,
                tint: const Color(0x2438BDF8), tintBottom: const Color(0x12152136),
                rimColor: const Color(0x4438BDF8),
                child: Row(children: [
                  if (personal.length > 1) IconButton(tooltip:'Предыдущий профиль', icon:const Icon(Icons.chevron_left_rounded),
                    onPressed:()=>step(-1), color:FlozColors.mintSoft),
                  Expanded(child: PressScale(
                    onTap:()=>_showSubscriptionSwitcher(context,ctrl),
                    child: Padding(padding:const EdgeInsets.symmetric(vertical:12),
                      child:Row(mainAxisAlignment: MainAxisAlignment.center,children:[
                        if (personal.length == 1) const Icon(Icons.layers_rounded,size:17,color:FlozColors.mintSoft),
                        if (personal.length == 1) const SizedBox(width:8),
                        Flexible(child: Text('Личные конфиги · ${index+1}/${personal.length}',
                        textAlign:TextAlign.center,maxLines:1,overflow:TextOverflow.ellipsis,
                        style:const TextStyle(fontWeight:FontWeight.w600,fontSize:14,color:FlozColors.ink))),
                        if(personal.length == 1) const Icon(Icons.unfold_more_rounded,color:FlozColors.mintSoft,size:17),
                      ])),
                  )),
                  if (personal.length > 1) IconButton(tooltip:'Следующий профиль',icon:const Icon(Icons.chevron_right_rounded),
                    onPressed:()=>step(1),color:FlozColors.mintSoft),
                ]),
              ),
            ],
            if (sub != null) ...[
              const SizedBox(height: 14),
              PressScale(
                scale: 0.985,
                onTap: (personal.isNotEmpty || ctrl.subscriptions.length >= 2 || sub.announce.isNotEmpty)
                    ? () => _showSubscriptionSwitcher(context, ctrl)
                    : null,
                child: LiquidGlass(
                  borderRadius: 18,
                  blur: 20,
                  tint: const Color(0x1E152236),
                  tintBottom: const Color(0x120A1220),
                  rimColor: const Color(0x38FFFFFF),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              sub.locked ? '🔒 ${sub.name}' : sub.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (ctrl.subscriptions.length >= 2 || personal.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: FlozColors.mint.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: FlozColors.mint.withValues(alpha: 0.28),
                                  width: 0.7,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    ctrl.subscriptions.length > 1 ? '${ctrl.primarySubIndex + 1}/${ctrl.subscriptions.length}' : 'Профили',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: FlozColors.mintSoft,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.unfold_more_rounded,
                                    size: 12,
                                    color: FlozColors.mintSoft,
                                  ),
                                ],
                              ),
                            ),
                          ] else if (sub.announce.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.info_outline_rounded,
                              size: 14,
                              color: FlozColors.mintSoft.withValues(alpha: 0.8),
                            ),
                          ],
                          const Spacer(),
                          const SizedBox(width: 8),
                        if (sub.totalBytes > 0)
                          Text(
                            sub.usedBytes >= sub.totalBytes
                                ? 'Лимит исчерпан'
                                : '${SubscriptionInfo.formatBytes(sub.usedBytes)} / ${SubscriptionInfo.formatBytes(sub.totalBytes)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: sub.usedBytes >= sub.totalBytes
                                  ? FlozColors.coral
                                  : FlozColors.secondary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
                      ],
                    ),
                    if (sub.totalBytes > 0) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: sub.usageRatio),
                          duration: const Duration(milliseconds: 520),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, _) => LinearProgressIndicator(
                            value: v,
                            minHeight: 4.5,
                            backgroundColor: const Color(0x1AFFFFFF),
                            color: sub.usageRatio >= 0.95
                                ? FlozColors.coral
                                : sub.usageRatio >= 0.80
                                    ? FlozColors.amber
                                    : FlozColors.mint,
                          ),
                        ),
                      ),
                    ] else if (sub.usedBytes > 0 || sub.expireAt != null) ...[
                      const SizedBox(height: 5),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            sub.usedBytes > 0
                                ? 'Потрачено ${SubscriptionInfo.formatBytes(sub.usedBytes)}'
                                : 'Трафик без ограничений',
                            style: const TextStyle(
                              fontSize: 11.2,
                              color: FlozColors.tertiary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (sub.expireAt != null)
                            Text(
                              'до ${sub.expireAt!.day.toString().padLeft(2, '0')}.${sub.expireAt!.month.toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                fontSize: 11.2,
                                color: FlozColors.mintSoft,
                              ),
                            ),
                        ],
                      ),
                    ],
                    ],
                  ),
                ),
              ),
            ],

            const Spacer(flex: 2),

            LiquidGlass(
              borderRadius: 99,
              blur: 16,
              shadow: false,
              tint: statusColor.withValues(alpha: 0.16),
              tintBottom: statusColor.withValues(alpha: 0.08),
              rimColor: statusColor.withValues(alpha: 0.40),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Row(
                  key: ValueKey(statusText),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                        boxShadow: isOn
                            ? [
                                BoxShadow(
                                  color: statusColor.withValues(alpha: 0.7),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 260),
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 34,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: isOn ? FlozColors.ink : const Color(0xFF7B8580),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: ValueListenableBuilder<Duration>(
                valueListenable: ctrl.sessionDurationNotifier,
                builder: (_, d, _) => Text(
                  FlozController.formatDuration(
                    d == Duration.zero ? ctrl.sessionDuration : d,
                  ),
                ),
              ),
            ),
            if (isOn && NativeStatusBridge.isSupported) ...[
              const SizedBox(height: 4),
              ValueListenableBuilder<TrafficStatsSnapshot>(
                valueListenable: ctrl.trafficNotifier,
                builder: (_, t, __) => LiquidGlass(
                  borderRadius: 99,
                  blur: 14,
                  shadow: false,
                  tint: const Color(0x1838BDF8),
                  tintBottom: const Color(0x0A38BDF8),
                  rimColor: const Color(0x2E7DD3FC),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3.5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.arrow_downward_rounded, size: 12, color: FlozColors.mint),
                      const SizedBox(width: 2),
                      Text(
                        TrafficStatsSnapshot.formatSpeed(t.rxBps),
                        style: const TextStyle(
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                          color: FlozColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_upward_rounded, size: 12, color: FlozColors.mintSoft),
                      const SizedBox(width: 2),
                      Text(
                        TrafficStatsSnapshot.formatSpeed(t.txBps),
                        style: const TextStyle(
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                          color: FlozColors.secondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (t.totalBytes > 0) ...[
                        const SizedBox(width: 8),
                        Text(
                          TrafficStatsSnapshot.formatBytes(t.totalBytes),
                          style: const TextStyle(
                            fontSize: 11.0,
                            fontWeight: FontWeight.w500,
                            color: FlozColors.tertiary,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 4),

            ConnectOrb(
              status: ctrl.status,
              onTap: ctrl.toggleConnect,
            ),
            const SizedBox(height: 2),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                !ctrl.canAttemptConnection
                    ? 'В этой сборке VPN недоступен. Трафик не защищён.'
                    : ctrl.lastVpnError != null
                        ? 'Не удалось подключиться — проверьте детали'
                        : isOn
                            ? 'Нажмите, чтобы отключить'
                            : isBusy
                                ? 'Подбираем быстрый маршрут...'
                                : (ctrl.settings.autoPickFastest
                                    ? 'Быстрое подключение к лучшему серверу'
                                    : 'Нажмите, чтобы включить защиту'),
                key: ValueKey('${isOn}_${isBusy}_${ctrl.lastVpnError != null}'),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.2,
                  color: ctrl.lastVpnError != null
                      ? FlozColors.amber
                      : FlozColors.secondary,
                ),
              ),
            ),

            const Spacer(flex: 2),

            PressScale(
              onTap: onOpenChecks,
              child: LiquidGlass(
                borderRadius: 16,
                blur: 20,
                tint: const Color(0x1D23322B),
                tintBottom: const Color(0x120A1220),
                rimColor: const Color(0x36FFFFFF),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 9,
                        runSpacing: 6,
                        children: [
                          _QuickChip(label: 'YouTube', color: _dotColor('youtube')),
                          _QuickChip(label: 'TG', color: _dotColor('telegram')),
                          _QuickChip(label: 'Discord', color: _dotColor('discord')),
                          _QuickChip(label: 'GPT', color: _dotColor('chatgpt')),
                        ],
                      ),
                    ),
                    const Text(
                      'Тест',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: FlozColors.mintSoft,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: FlozColors.mintSoft,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            PressScale(
              onTap: onOpenLocations,
              child: LiquidGlass(
                borderRadius: 20,
                blur: 22,
                emeraldGlow: isOn,
                tint: isOn
                    ? const Color(0x24152840)
                    : const Color(0x1E152236),
                tintBottom: const Color(0x12101815),
                rimColor: isOn
                    ? FlozColors.mintSoft.withValues(alpha: 0.44)
                    : const Color(0x38FFFFFF),
                padding: const EdgeInsets.all(12),
                child: node == null
                    ? const Row(
                        children: [
                          SquircleIcon(
                            icon: Icons.public_rounded,
                            color: Color(0xFF162436),
                            iconColor: FlozColors.mint,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text('Добавьте свою подписку'),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: FlozColors.tertiary),
                        ],
                      )
                    : Row(
                        children: [
                          CountrySquircle(code: node.country, size: 42),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  node.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (showAutoTag) ...[
                                  const SizedBox(height: 2),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 11.5,
                                        color: FlozColors.mintSoft.withValues(alpha: 0.85),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Автовыбор · резерв',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: FlozColors.mintSoft.withValues(alpha: 0.82),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          if(node.locked) const Icon(Icons.lock_rounded,size:16,color:FlozColors.mintSoft),
                          LatencyLabel(pingMs: node.pingMs),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: FlozColors.tertiary,
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 10),

            // Gliding Liquid Glass segmented control
            LiquidGlass(
              borderRadius: 16,
              blur: 18,
              shadow: false,
              tint: const Color(0x1C202D27),
              tintBottom: const Color(0x100E1512),
              rimColor: const Color(0x32FFFFFF),
              padding: const EdgeInsets.all(4),
              child: SizedBox(
                height: 36,
                child: Stack(
                  children: [
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutBack,
                      alignment: Alignment(-1.0 + modeIndex.toDouble(), 0),
                      child: FractionallySizedBox(
                        widthFactor: 1 / RoutingMode.values.length,
                        heightFactor: 1.0,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0x34FFFFFF), Color(0x1A38BDF8)],
                            ),
                            border: Border.all(
                              color: const Color(0x42FFFFFF),
                              width: 0.8,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: RoutingMode.values.map((m) {
                        final active = ctrl.routingMode == m;
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => ctrl.setRoutingMode(m),
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 180),
                                style: TextStyle(
                                  fontFamily: 'Roboto',
                                  fontSize: 12.8,
                                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                  color: active ? FlozColors.mintSoft : FlozColors.secondary,
                                ),
                                child: Text(m.label),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          width: 6.5,
          height: 6.5,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: FlozColors.ink,
          ),
        ),
      ],
    );
  }
}


Future<void> _showSubscriptionSwitcher(BuildContext context, FlozController ctrl) async {
  HapticFeedback.selectionClick();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xB303060C),
    builder: (ctx) {
      final bottomPad = MediaQuery.paddingOf(ctx).bottom;
      final personal = ctrl.personalProfiles;
      final activeId = ctrl.primarySub?.id;
      return Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, 14 + bottomPad),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: LiquidGlass(
            borderRadius: 30,
            enableBlur: false,
            shadow: false,
            tint: const Color(0xF0112035),
            tintBottom: const Color(0xF707101C),
            rimColor: const Color(0x48FFFFFF),
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                    const Expanded(
                      child: Text(
                        'Все профили',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${ctrl.subscriptions.length + personal.length}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: FlozColors.secondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: ctrl.subscriptions.length + personal.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 9),
                    itemBuilder: (_, i) {
                      if(i < personal.length) {
                        final profile=personal[i];
                        final checked=activeId==null && profile.id==ctrl.activeServer?.id;
                        return PressScale(
                          onTap:(){
                            if(!checked) ctrl.selectServer(profile.id);
                            Navigator.of(ctx).pop();
                          },
                          child: LiquidGlass(
                            borderRadius:18, shadow:false,
                            tint:checked?const Color(0x3038BDF8):const Color(0x14FFFFFF),
                            tintBottom:const Color(0x08FFFFFF),
                            rimColor:checked?const Color(0x6838BDF8):const Color(0x22FFFFFF),
                            padding:const EdgeInsets.all(13),
                            child:Row(children:[
                              CountrySquircle(code:profile.country,size:36),
                              const SizedBox(width:12),
                              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                                Text(profile.displayName,maxLines:1,overflow:TextOverflow.ellipsis,
                                  style:const TextStyle(fontWeight:FontWeight.w600)),
                                Text(profile.locked?'Защищённый профиль':'Личный конфиг',
                                  style:const TextStyle(fontSize:12,color:FlozColors.secondary))
                              ])),
                              if(profile.locked) const Icon(Icons.lock_rounded,size:16,color:FlozColors.mintSoft),
                              const SizedBox(width:10),_SubAppleCheck(checked:checked),
                            ]),
                          ),
                        );
                      }
                      final s = ctrl.subscriptions[i-personal.length];
                      final selected = s.id == activeId;
                      final nodeCount = ctrl.servers.where((n) => n.group == s.name).length;
                      final quotaText = s.totalBytes > 0
                          ? (s.usedBytes >= s.totalBytes
                              ? 'Лимит исчерпан'
                              : '${SubscriptionInfo.formatBytes(s.usedBytes)} / ${SubscriptionInfo.formatBytes(s.totalBytes)}')
                          : (s.usedBytes > 0
                              ? 'Безлимит · ${SubscriptionInfo.formatBytes(s.usedBytes)}'
                              : 'Безлимит');
                      return PressScale(
                        scale: 0.985,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ctrl.selectSubscription(s.id);
                          Navigator.of(ctx).pop();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.fromLTRB(13, 12, 12, 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            color: selected
                                ? FlozColors.mint.withValues(alpha: 0.13)
                                : const Color(0x12FFFFFF),
                            border: Border.all(
                              color: selected
                                  ? FlozColors.mint.withValues(alpha: 0.45)
                                  : const Color(0x22FFFFFF),
                              width: selected ? 1.1 : 0.8,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s.locked ? '🔒 ${s.name}' : s.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600,
                                        color: FlozColors.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  _SubAppleCheck(checked: selected),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      '$quotaText · $nodeCount серв.',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: FlozColors.secondary,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                  if (s.expireAt != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      'до ${s.expireAt!.day.toString().padLeft(2, '0')}.${s.expireAt!.month.toString().padLeft(2, '0')}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: FlozColors.mintSoft,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (s.totalBytes > 0) ...[
                                const SizedBox(height: 7),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: s.usageRatio,
                                    minHeight: 3.5,
                                    backgroundColor: const Color(0x1AFFFFFF),
                                    color: s.usageRatio >= 0.95
                                        ? FlozColors.coral
                                        : s.usageRatio >= 0.80
                                            ? FlozColors.amber
                                            : FlozColors.mint,
                                  ),
                                ),
                              ],
                              if (s.announce.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(11),
                                    color: const Color(0x16FFFFFF),
                                  ),
                                  child: Text(
                                    s.announce,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: FlozColors.mintSoft,
                                      height: 1.32,
                                    ),
                                  ),
                                ),
                              ],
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
      );
    },
  );
}

class _SubAppleCheck extends StatelessWidget {
  const _SubAppleCheck({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: 22,
      height: 22,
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
          width: checked ? 1.1 : 1.4,
        ),
      ),
      alignment: Alignment.center,
      child: AnimatedScale(
        scale: checked ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 200),
        curve: checked ? Curves.easeOutBack : Curves.easeInCubic,
        child: const Icon(
          Icons.check_rounded,
          size: 14,
          color: Color(0xFF041320),
        ),
      ),
    );
  }
}
