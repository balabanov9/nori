import '../models/floz_models.dart';

class _NodeHealth {
  double? ewmaMs;
  int failures = 0;
  DateTime? lastFailureAt;
}

/// Smart VLESS/Xray server selection engine combining:
/// - EWMA smoothed latency (filters transient LTE jitter spikes)
/// - Hiddify-style failure penalty with automatic cooldown decay
/// - Mihomo/FlClashX-style anti-flapping hysteresis ([toleranceMs])
/// - Favorite bonus ([-favoriteBonusMs]) so starred servers win close ties
/// - Automatic mobile/bypass fallback when primary foreign nodes are blocked
class AutoSelectEngine {
  AutoSelectEngine({
    this.toleranceMs = 45.0,
    this.favoriteBonusMs = 20.0,
    this.failurePenaltyMs = 350.0,
    this.ewmaAlpha = 0.45,
    this.penaltyDecay = const Duration(minutes: 10),
  });

  final double toleranceMs;
  final double favoriteBonusMs;
  final double failurePenaltyMs;
  final double ewmaAlpha;
  final Duration penaltyDecay;

  final Map<String, _NodeHealth> _health = {};

  /// Identifies mobile-carrier / RU-whitelist / reserve nodes that should only
  /// be picked automatically when primary international nodes are unavailable
  /// (or included as a 3rd failover safety net inside Xray's balancer).
  static bool isBypassNode(ServerNode s) {
    if (s.country == 'RU') return true;
    final n = s.name.toLowerCase();
    return n.contains('обход') ||
        n.contains('bypass') ||
        n.contains('whitelist') ||
        n.contains('белый') ||
        n.contains('белые списки') ||
        n.contains('все операторы') ||
        n.contains('сфо') ||
        n.contains('резерв');
  }

  /// Updates smoothed latency and clears/adds penalties from a ping measurement.
  void recordPing(String nodeId, int pingMs, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    final h = _health.putIfAbsent(nodeId, _NodeHealth.new);
    if (pingMs > 0 && pingMs < 5000) {
      h.ewmaMs = h.ewmaMs == null
          ? pingMs.toDouble()
          : (ewmaAlpha * pingMs + (1.0 - ewmaAlpha) * h.ewmaMs!);
      if (h.failures > 0) {
        h.failures = (h.failures - 1).clamp(0, 5);
        if (h.failures == 0) h.lastFailureAt = null;
      }
    } else if (pingMs < 0) {
      h.failures = (h.failures + 1).clamp(1, 5);
      h.lastFailureAt = ts;
    }
  }

  /// Penalizes a node that failed to connect or dropped the tunnel.
  void recordFailure(String nodeId, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    final h = _health.putIfAbsent(nodeId, _NodeHealth.new);
    h.failures = (h.failures + 2).clamp(1, 5);
    h.lastFailureAt = ts;
  }

  /// Resets penalties for a node that successfully established a tunnel.
  void recordConnectSuccess(String nodeId) {
    final h = _health[nodeId];
    if (h != null) {
      h.failures = 0;
      h.lastFailureAt = null;
    }
  }

  void clear() => _health.clear();

  int activeFailures(String nodeId, {DateTime? now}) {
    final h = _health[nodeId];
    if (h == null || h.failures <= 0) return 0;
    final last = h.lastFailureAt;
    if (last != null && (now ?? DateTime.now()).difference(last) >= penaltyDecay) {
      h.failures = 0;
      h.lastFailureAt = null;
      return 0;
    }
    return h.failures;
  }

  double effectiveScore(ServerNode node, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    final h = _health[node.id];
    final baseLatency = (h?.ewmaMs ?? node.pingMs?.toDouble() ?? 9999.0);
    final fails = activeFailures(node.id, now: ts);
    final penalty = fails * failurePenaltyMs;
    final favBonus = node.favorite ? favoriteBonusMs : 0.0;
    return (baseLatency + penalty - favBonus).clamp(1.0, 99999.0);
  }

  List<ServerNode> _rankPool(List<ServerNode> pool, {DateTime? now}) {
    final ranked = List<ServerNode>.from(pool);
    ranked.sort((a, b) {
      final fa = activeFailures(a.id, now: now);
      final fb = activeFailures(b.id, now: now);
      if ((fa == 0) != (fb == 0)) return fa == 0 ? -1 : 1;
      return effectiveScore(a, now: now).compareTo(effectiveScore(b, now: now));
    });
    return ranked;
  }

  /// Picks the best reachable node from [candidates] with hysteresis ([toleranceMs])
  /// so a healthy [currentId] is not swapped for insignificant ping jitter.
  ServerNode? pickBest(
    List<ServerNode> candidates, {
    String? currentId,
    Set<String> excludeIds = const {},
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final reachable = candidates
        .where(
          (s) =>
              !excludeIds.contains(s.id) &&
              s.pingMs != null &&
              s.pingMs! > 0 &&
              s.pingMs! < 5000,
        )
        .toList();
    if (reachable.isEmpty) return null;

    final primary = reachable.where((s) => !isBypassNode(s)).toList();
    final pool = primary.isNotEmpty ? primary : reachable;
    final ranked = _rankPool(pool, now: ts);
    final best = ranked.first;

    if (currentId != null && currentId != best.id) {
      final current = ranked.where((s) => s.id == currentId).firstOrNull;
      if (current != null && activeFailures(current.id, now: ts) == 0) {
        final curScore = effectiveScore(current, now: ts);
        final bestScore = effectiveScore(best, now: ts);
        if (curScore - bestScore < toleranceMs) {
          return current;
        }
      }
    }
    return best;
  }

  /// Selects up to [maxTotal] nodes (default 3) for Xray's native `burstObservatory`
  /// zero-downtime failover pool: `[primary, backup1, backup2]`.
  /// When a healthy mobile/bypass node exists in [candidates], keeps one slot as a
  /// resilience backup for strict LTE/carrier networks.
  List<ServerNode> pickFailoverPool(
    List<ServerNode> candidates, {
    required ServerNode primary,
    int maxTotal = 3,
    DateTime? now,
  }) {
    if (maxTotal <= 1 || candidates.length <= 1) return [primary];
    final ts = now ?? DateTime.now();
    final pool = <ServerNode>[primary];
    final used = <String>{primary.id};

    final others = candidates
        .where((s) => !used.contains(s.id) && !s.isDemo && (s.pingMs == null || s.pingMs! > 0))
        .toList();
    if (others.isEmpty) return pool;

    final rankedPrimary = _rankPool(
      others.where((s) => !isBypassNode(s)).toList(),
      now: ts,
    );
    final rankedBypass = _rankPool(
      others.where(isBypassNode).toList(),
      now: ts,
    );

    // Reserve the last slot for the best healthy mobile-bypass node if available,
    // while filling primary slots with the fastest low-latency backups.
    final reserveBypass = rankedBypass.isNotEmpty && !isBypassNode(primary) && maxTotal >= 3;
    final primaryLimit = reserveBypass ? maxTotal - 1 : maxTotal;

    for (final node in rankedPrimary) {
      if (pool.length >= primaryLimit) break;
      if (used.add(node.id)) pool.add(node);
    }
    for (final node in rankedBypass) {
      if (pool.length >= maxTotal) break;
      if (used.add(node.id)) pool.add(node);
    }
    for (final node in rankedPrimary) {
      if (pool.length >= maxTotal) break;
      if (used.add(node.id)) pool.add(node);
    }
    return pool;
  }
}
