import 'dart:convert';

import 'package:flozvpn_app/models/floz_models.dart';
import 'package:flozvpn_app/services/auto_select_engine.dart';
import 'package:flozvpn_app/services/xray_config.dart';
import 'package:flutter_test/flutter_test.dart';

ServerNode _node(
  String id,
  String name, {
  String country = 'NL',
  int? pingMs,
  bool favorite = false,
  ProxyProtocol protocol = ProxyProtocol.vless,
  String host = 'node.example.com',
}) =>
    ServerNode(
      id: id,
      name: name,
      country: country,
      protocol: protocol,
      host: host,
      port: 443,
      uuidOrPass: '00000000-0000-0000-0000-000000000001',
      group: 'Sub',
      rawUri: 'vless://00000000-0000-0000-0000-000000000001@$host:443?security=reality&pbk=abc&sid=01#$country',
      pingMs: pingMs,
      favorite: favorite,
    );

void main() {
  test('AutoSelectEngine applies hysteresis tolerance, EWMA, favorites, and failure penalties', () {
    final engine = AutoSelectEngine();
    final fi = _node('fi', 'Финляндия', country: 'FI', pingMs: 55);
    final nl = _node('nl', 'Нидерланды', country: 'NL', pingMs: 42);
    final de = _node('de', 'Германия', country: 'DE', pingMs: 95);
    final ru = _node('ru', 'Обход · Мобильный LTE', country: 'RU', pingMs: 18);

    // Skips RU/bypass while primary nodes are healthy; picks fastest primary (nl: 42ms)
    expect(engine.pickBest([fi, nl, de, ru])?.id, 'nl');

    // Hysteresis (45ms): stays on healthy `fi` (55ms) instead of flapping to `nl` (42ms, only 13ms diff)
    expect(engine.pickBest([fi, nl, de, ru], currentId: 'fi')?.id, 'fi');

    // Switches away from `de` (95ms) to `nl` (42ms, 53ms faster > 45ms tolerance)
    expect(engine.pickBest([fi, nl, de, ru], currentId: 'de')?.id, 'nl');

    // Failure penalty: if `nl` fails to connect, `fi` wins immediately
    engine.recordFailure('nl');
    expect(engine.pickBest([fi, nl, de, ru], currentId: 'nl')?.id, 'fi');

    // Cooldown clears failure penalty after decay window
    final later = DateTime.now().add(const Duration(minutes: 15));
    expect(engine.activeFailures('nl', now: later), 0);
    expect(engine.pickBest([fi, nl, de, ru], now: later)?.id, 'nl');

    // Favorite bonus (-20ms): starred `fi` (55ms -> score 35) beats `nl` (42ms)
    fi.favorite = true;
    expect(engine.pickBest([fi, nl, de, ru], now: later)?.id, 'fi');

    // Mobile carrier strict fallback: when all primary nodes are dead (-1), picks healthy bypass node!
    fi.pingMs = -1;
    nl.pingMs = -1;
    de.pingMs = -1;
    expect(engine.pickBest([fi, nl, de, ru])?.id, 'ru');
  });

  test('AutoSelectEngine builds 3-node failover pool with mobile-bypass safety slot', () {
    final engine = AutoSelectEngine();
    final fi = _node('fi', 'Финляндия', country: 'FI', pingMs: 35, host: 'fi.example.com');
    final nl = _node('nl', 'Нидерланды', country: 'NL', pingMs: 48, host: 'nl.example.com');
    final de = _node('de', 'Германия', country: 'DE', pingMs: 60, host: 'de.example.com');
    final lte = _node('lte', 'Обход · Мобильный LTE', country: 'RU', pingMs: 25, host: 'lte.example.com');

    final pool = engine.pickFailoverPool([fi, nl, de, lte], primary: fi, maxTotal: 3);
    expect(pool.map((n) => n.id).toList(), ['fi', 'nl', 'lte']);

    final jsonStr = XrayConfigBuilder.buildJson(
      active: fi,
      servers: [fi, nl, de, lte],
      failoverNodes: pool,
      mode: RoutingMode.rule,
      settings: FlozSettings(fragmentMode: 'soft', blockQuic: true),
    );
    final cfg = jsonDecode(jsonStr) as Map<String, dynamic>;

    // Burst observatory + leastLoad balancer + proxy_0 fallback
    expect(cfg['burstObservatory']['subjectSelector'], ['proxy_']);
    final balancers = cfg['routing']['balancers'] as List;
    expect(balancers.length, 1);
    expect(balancers.first['tag'], 'auto_pool');
    expect(balancers.first['fallbackTag'], 'proxy_0');
    expect(balancers.first['strategy']['type'], 'leastLoad');

    final rules = (cfg['routing']['rules'] as List).cast<Map<String, dynamic>>();
    expect(rules.last['balancerTag'], 'auto_pool');

    // All 3 proxy outbounds have mobile LTE keep-alive (tcpKeepAliveIdle: 30) & fragment dialerProxy
    final outbounds = (cfg['outbounds'] as List).cast<Map<String, dynamic>>();
    final proxyObs = outbounds.where((o) => (o['tag'] as String).startsWith('proxy_')).toList();
    expect(proxyObs.length, 3);
    for (final ob in proxyObs) {
      final sock = ob['streamSettings']['sockopt'] as Map<String, dynamic>;
      expect(sock['tcpKeepAliveIdle'], 30);
      expect(sock['tcpKeepAliveInterval'], 15);
      expect(sock['dialerProxy'], 'fragment-reality');
    }

    // All 3 failover domain hosts are pinned to localhost DNS (no DNS deadlock)
    final dnsLocal = (cfg['dns']['servers'] as List).first as Map<String, dynamic>;
    expect(dnsLocal['address'], 'localhost');
    expect(
      (dnsLocal['domains'] as List).toSet(),
      containsAll(['full:fi.example.com', 'full:nl.example.com', 'full:lte.example.com']),
    );

    // iOS PacketTunnel adaptation preserves burstObservatory and balancer cleanly
    final iosCfg = jsonDecode(
      XrayConfigBuilder.forPacketTunnel(jsonStr, custom: false),
    ) as Map<String, dynamic>;
    expect(iosCfg['burstObservatory']['subjectSelector'], ['proxy_']);
    expect((iosCfg['routing']['balancers'] as List).first['tag'], 'auto_pool');
    expect((iosCfg['routing']['rules'] as List).first['outboundTag'], 'device-dns');
  });
}
