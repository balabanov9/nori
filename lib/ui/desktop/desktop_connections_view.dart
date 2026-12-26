import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/mihomo_models.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import 'desktop_chrome.dart';

class DesktopConnectionsView extends StatefulWidget {
  const DesktopConnectionsView({
    super.key,
    required this.ctrl,
    this.previewSnapshot,
  });

  final FlozController ctrl;
  final MihomoConnectionsSnapshot? previewSnapshot;

  @override
  State<DesktopConnectionsView> createState() => _DesktopConnectionsViewState();
}

class _DesktopConnectionsViewState extends State<DesktopConnectionsView> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  MihomoConnectionsSnapshot _snap = MihomoConnectionsSnapshot.empty;
  Timer? _timer;
  int _refreshId = 0;

  @override
  void initState() {
    super.initState();
    if (widget.previewSnapshot != null) {
      _snap = widget.previewSnapshot!;
    } else {
      _refresh();
      _timer = Timer.periodic(const Duration(milliseconds: 1400), (_) => _refresh());
    }
  }

  Future<void> _refresh() async {
    final id = ++_refreshId;
    if (!widget.ctrl.mihomo.isRunning) {
      if (_snap != MihomoConnectionsSnapshot.empty && mounted) {
        setState(() => _snap = MihomoConnectionsSnapshot.empty);
      }
      return;
    }
    final next = await widget.ctrl.mihomo.fetchConnections();
    if (mounted && id == _refreshId) {
      setState(() => _snap = widget.ctrl.mihomo.isRunning ? next : MihomoConnectionsSnapshot.empty);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final rows = q.isEmpty
        ? _snap.connections
        : _snap.connections
            .where(
              (c) =>
                  c.host.toLowerCase().contains(q) ||
                  c.process.toLowerCase().contains(q) ||
                  c.rule.toLowerCase().contains(q),
            )
            .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
          child: Row(
            children: [
              _metricChip('Активных', '${_snap.connections.length}', FlozColors.mint),
              const SizedBox(width: 8),
              _metricChip('Скачано', formatTrafficBytes(_snap.downloadTotal), FlozColors.mintSoft),
              const SizedBox(width: 8),
              _metricChip('Отдано', formatTrafficBytes(_snap.uploadTotal), const Color(0xFF93C5FD)),
              const SizedBox(width: 14),
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v),
                    style: const TextStyle(fontSize: 12.8, color: FlozColors.ink),
                    decoration: InputDecoration(
                      hintText: 'Фильтр по домену, процессу или правилу…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 16, color: FlozColors.tertiary),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      fillColor: const Color(0x14FFFFFF),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              DesktopPillButton(
                icon: Icons.close_rounded,
                label: 'Закрыть все',
                accent: FlozColors.coral,
                onTap: () async {
                  await widget.ctrl.mihomo.closeAllConnections();
                  await _refresh();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    widget.ctrl.mihomo.isRunning || widget.previewSnapshot != null
                        ? 'Нет активных соединений'
                        : 'Подключите VPN, чтобы видеть активные соединения Mihomo',
                    style: const TextStyle(fontSize: 13.5, color: FlozColors.secondary),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final c = rows[idx];
                    final isDirect = c.chains.any((e) => e.toUpperCase() == 'DIRECT');
                    final isReject = c.chains.any((e) => e.toUpperCase() == 'REJECT');
                    final badgeColor = isReject
                        ? FlozColors.coral
                        : (isDirect ? FlozColors.secondary : FlozColors.mint);
                    final routeLabel = isReject ? 'REJECT' : (isDirect ? 'DIRECT' : 'PROXY');

                    return DesktopGlassCard(
                      borderRadius: 15,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: badgeColor.withValues(alpha: 0.14),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              c.network == 'UDP' ? Icons.bolt_rounded : Icons.language_rounded,
                              size: 17,
                              color: badgeColor,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.port.isNotEmpty ? '${c.host}:${c.port}' : c.host,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.2,
                                    fontWeight: FontWeight.w600,
                                    color: FlozColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  [
                                    if (c.process.isNotEmpty) c.process,
                                    c.network,
                                    if (c.rule.isNotEmpty) c.rule,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.4, color: FlozColors.secondary),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(99),
                              color: badgeColor.withValues(alpha: 0.16),
                              border: Border.all(color: badgeColor.withValues(alpha: 0.36), width: 0.7),
                            ),
                            child: Text(
                              routeLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: badgeColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          SizedBox(
                            width: 152,
                            child: Text(
                              '↓ ${formatTrafficBytes(c.download)} · ↑ ${formatTrafficBytes(c.upload)}',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 11.4,
                                color: FlozColors.secondary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            onPressed: () async {
                              await widget.ctrl.mihomo.closeConnection(c.id);
                              await _refresh();
                            },
                            icon: const Icon(Icons.close_rounded, size: 15, color: FlozColors.tertiary),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _metricChip(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: const Color(0x14FFFFFF),
        border: Border.all(color: const Color(0x1EFFFFFF), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: ', style: const TextStyle(fontSize: 11.8, color: FlozColors.secondary)),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.2,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
