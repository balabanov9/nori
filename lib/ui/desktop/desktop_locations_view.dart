import 'package:flutter/material.dart';

import '../../models/floz_models.dart';
import '../../state/floz_controller.dart';
import '../../theme/floz_theme.dart';
import '../widgets/ios_group.dart';
import 'desktop_chrome.dart';

class DesktopLocationsView extends StatefulWidget {
  const DesktopLocationsView({
    super.key,
    required this.ctrl,
    required this.onOpenImport,
  });

  final FlozController ctrl;
  final VoidCallback onOpenImport;

  @override
  State<DesktopLocationsView> createState() => _DesktopLocationsViewState();
}

class _DesktopLocationsViewState extends State<DesktopLocationsView> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  bool _onlyFavorites = false;
  bool _sortByPing = false;
  ProxyProtocol? _protocolFilter;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ServerNode> _filteredNodes() {
    var list = List<ServerNode>.from(widget.ctrl.visibleServers);
    if (_onlyFavorites) {
      list = list.where((n) => n.favorite).toList();
    }
    if (_protocolFilter != null) {
      list = list.where((n) => n.protocol == _protocolFilter).toList();
    }
    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      list = list
          .where(
            (n) =>
                n.displayName.toLowerCase().contains(q) ||
                n.country.toLowerCase().contains(q) ||
                n.protocol.label.toLowerCase().contains(q),
          )
          .toList();
    }
    if (_sortByPing) {
      list.sort((a, b) {
        int rank(int? p) => (p == null || p <= 0) ? 999999 : p;
        return rank(a.pingMs).compareTo(rank(b.pingMs));
      });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final nodes = _filteredNodes();

    return Column(
      children: [
        // macOS filter & search toolbar
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v),
                    style: const TextStyle(fontSize: 13, color: FlozColors.ink),
                    decoration: InputDecoration(
                      hintText: 'Поиск сервера, страны или протокола…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 17, color: FlozColors.tertiary),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                      fillColor: const Color(0x14FFFFFF),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0x20FFFFFF)),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              DesktopPillButton(
                icon: Icons.star_rounded,
                label: 'Избранное',
                active: _onlyFavorites,
                accent: FlozColors.amber,
                onTap: () => setState(() => _onlyFavorites = !_onlyFavorites),
              ),
              const SizedBox(width: 8),
              DesktopPillButton(
                icon: Icons.swap_vert_rounded,
                label: 'По пингу',
                active: _sortByPing,
                onTap: () => setState(() => _sortByPing = !_sortByPing),
              ),
              const SizedBox(width: 8),
              DesktopPillButton(
                icon: ctrl.isPingingAll ? Icons.stop_rounded : Icons.speed_rounded,
                label: ctrl.isPingingAll
                    ? '${ctrl.pingCompleted}/${ctrl.pingTotal}'
                    : 'Пинг всех',
                active: ctrl.isPingingAll,
                onTap: () => ctrl.isPingingAll ? ctrl.cancelPingAll() : ctrl.pingAll(),
              ),
            ],
          ),
        ),

        // Subscription selector & protocol chips
        if (ctrl.subscriptions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Row(
              children: [
                Expanded(
                  child: PopupMenuButton<Object>(
                    tooltip: 'Выбрать профиль',
                    position: PopupMenuPosition.under,
                    color: const Color(0xFF142137),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    onSelected: (choice) {
                      if (choice is SubscriptionInfo) ctrl.selectSubscription(choice.id);
                      if (choice is ServerNode) ctrl.selectServer(choice.id);
                      _searchCtrl.clear();
                      setState(() {
                        _query = '';
                        _protocolFilter = null;
                        _onlyFavorites = false;
                      });
                    },
                    itemBuilder: (_) => [
                      for (final sub in ctrl.subscriptions)
                        CheckedPopupMenuItem<Object>(
                          value: sub,
                          checked: sub.id == ctrl.primarySub?.id,
                          child: Text('${sub.name} (${sub.count})', maxLines: 2, overflow: TextOverflow.ellipsis),
                        ),
                      if (ctrl.personalProfiles.isNotEmpty) const PopupMenuDivider(),
                      for (final node in ctrl.personalProfiles)
                        CheckedPopupMenuItem<Object>(
                          value: node,
                          checked: node.id == ctrl.activeServerId && ctrl.primarySub == null,
                          child: Text('Личный · ${node.displayName}', maxLines: 2, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        const Icon(Icons.layers_rounded, size: 16, color: FlozColors.mintSoft),
                        const SizedBox(width: 8),
                        Flexible(child: Text(
                          ctrl.primarySub?.name ?? 'Личные профили',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        )),
                        const Icon(Icons.unfold_more_rounded, size: 17, color: FlozColors.mintSoft),
                      ]),
                    ),
                  ),
                ),
                for (final proto in const [ProxyProtocol.vless, ProxyProtocol.hysteria2, ProxyProtocol.trojan])
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: DesktopPillButton(
                      icon: Icons.label_outline_rounded,
                      label: proto.label,
                      active: _protocolFilter == proto,
                      onTap: () => setState(
                        () => _protocolFilter = _protocolFilter == proto ? null : proto,
                      ),
                    ),
                  ),
              ],
            ),
          ),

        // 2-column Apple Glass Server Grid
        Expanded(
          child: nodes.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.public_off_rounded, size: 42, color: FlozColors.tertiary),
                      const SizedBox(height: 10),
                      const Text(
                        'Локации не найдены',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: FlozColors.ink),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: widget.onOpenImport,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Импортировать подписку'),
                      ),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 490,
                    mainAxisExtent: 76,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: nodes.length,
                  itemBuilder: (_, idx) {
                    final node = nodes[idx];
                    final selected = ctrl.activeServerId == node.id;
                    final pinging = ctrl.isPingingNode(node.id);
                    return _DesktopServerTile(
                      node: node,
                      selected: selected,
                      pinging: pinging,
                      onTap: () => ctrl.selectServer(node.id),
                      onFavorite: () => ctrl.toggleFavorite(node),
                      onPing: () => ctrl.pingOne(node),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DesktopServerTile extends StatefulWidget {
  const _DesktopServerTile({
    required this.node,
    required this.selected,
    required this.pinging,
    required this.onTap,
    required this.onFavorite,
    required this.onPing,
  });

  final ServerNode node;
  final bool selected;
  final bool pinging;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onPing;

  @override
  State<_DesktopServerTile> createState() => _DesktopServerTileState();
}

class _DesktopServerTileState extends State<_DesktopServerTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: widget.selected
                  ? const [Color(0x301B3B5E), Color(0x180B182A)]
                  : (_hover
                      ? const [Color(0x221A2B42), Color(0x140D1624)]
                      : const [Color(0x18131E2E), Color(0x120A101B)]),
            ),
            border: Border.all(
              color: widget.selected
                  ? FlozColors.mint.withValues(alpha: 0.56)
                  : (_hover ? const Color(0x30FFFFFF) : const Color(0x1CFFFFFF)),
              width: widget.selected ? 1.15 : 0.85,
            ),
          ),
          child: Row(
            children: [
              CountrySquircle(code: n.country, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.6,
                        fontWeight: FontWeight.w600,
                        color: FlozColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        ProtocolTag(protocol: n.protocol),
                        const SizedBox(width: 6),
                        if (n.security.isNotEmpty)
                          Flexible(
                            child: Text(
                              n.security.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: FlozColors.secondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: widget.onFavorite,
                icon: Icon(
                  n.favorite ? Icons.star_rounded : Icons.star_border_rounded,
                  size: 17,
                  color: n.favorite ? FlozColors.amber : FlozColors.tertiary,
                ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: widget.onPing,
                child: widget.pinging
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: FlozColors.mint),
                      )
                    : LatencyLabel(pingMs: n.pingMs),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
