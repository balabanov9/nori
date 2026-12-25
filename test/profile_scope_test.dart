import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flozvpn_app/state/floz_controller.dart';
import 'package:flozvpn_app/services/storage_service.dart';
import 'package:flozvpn_app/models/floz_models.dart';

const first = 'https://provider.example/a';
const second = 'https://provider.example/b';
const pl = 'vless://p@pl.example:443#PL';
const us = 'vless://u@us.example:443#US';

http.Response feed(http.Request req) => http.Response(
  req.url.path == '/a'
      ? List.generate(36, (i) => 'vless://a$i@nl$i.example:443#NL$i').join('\n')
      : 'vless://a0@nl0.example:443#NL0\nvless://b@de.example:443#DE',
  200,
  headers: {'profile-title': 'Same'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FlozController c;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    c = FlozController(seedDemo: false);
    c.settings.sendHwid = false;
    c.settings.haptics = false;
  });
  tearDown(() => c.dispose());

  test(
    '36 + 1 stays 36 or 1, never 37, including after reload',
    () => http.runWithClient(() async {
      await c.importInput(first);
      final a = c.primarySub!;
      await c.importInput(pl);
      expect(c.primarySub, isNull);
      expect(c.visibleServers.single.host, 'pl.example');
      final id = c.activeServerId;
      await c.refreshSubscription(a);
      expect(c.activeServerId, id);
      expect(c.visibleServers.single.host, 'pl.example');
      final snap = await StorageService().loadOrCreate();
      c.servers = snap.servers;
      c.subscriptions = snap.subscriptions;
      c.activeServerId = snap.activeId;
      expect(c.visibleServers.single.host, 'pl.example');
      c.selectSubscription(a.id);
      expect(c.visibleServers.length, 36);
      expect(c.primarySub!.count, 36);
      expect(c.visibleServers.every((s) => s.group == a.name), true);
      c.personalProfiles.single.pingMs = 1;
      c.visibleServers.last.pingMs = 80;
      expect(c.pickFastestNode()!.group, a.name);
      c.selectServer(id!);
      expect(c.pickFastestNode()!.id, id);
      await c.clearPersonalProfiles();
      expect(c.visibleServers.length, 36);
      expect(c.subscriptions.single.id, a.id);
    }, () => MockClient((request) async => feed(request))),
  );

  test(
    'same provider, title and shared endpoints remain distinct',
    () => http.runWithClient(() async {
      await c.importInput(first);
      final a = c.primarySub!;
      await c.importInput(second);
      final b = c.primarySub!;
      expect(a.name, isNot(b.name));
      expect(c.servers.length, 38);
      expect(c.visibleServers.length, 2);
      final active = c.activeServerId;
      await c.refreshSubscription(a);
      expect(c.primarySub!.id, b.id);
      expect(c.activeServerId, active);
      await c.refreshSubscription(b);
      expect(c.activeServerId, active);
      await c.deleteSubscription(a);
      expect(c.visibleServers.length, 2);
      expect(c.activeServerId, active);
    }, () => MockClient((request) async => feed(request))),
  );

  test(
    'an empty selected subscription cannot leak other servers',
    () => http.runWithClient(() async {
      await c.importInput(first);
      final a = c.primarySub!;
      await c.importInput(second);
      await c.importInput(us);
      c.servers.removeWhere((s) => s.group == a.name);
      c.selectSubscription(a.id);
      expect(c.visibleServers, isEmpty);
      expect(c.pickFastestNode(), isNull);
      c.toggleConnect();
      expect(c.status, TunnelStatus.disconnected);
      expect(c.lastVpnError, contains('нет серверов'));
    }, () => MockClient((request) async => feed(request))),
  );

  test('delete while refreshing cannot resurrect a subscription', () async {
    final pending = Completer<http.Response>();
    var delayed = false;
    await http.runWithClient(
      () async {
        await c.importInput(first, locked: true);
        final sub = c.primarySub!;
        await c.importInput(pl, locked: true);
        await c.importInput(us);
        delayed = true;
        final response = c.refreshSubscription(sub);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await c.deleteSubscription(sub);
        pending.complete(feed(http.Request('GET', Uri.parse(first))));
        await response;
        expect(c.subscriptions, isEmpty);
        expect(c.visibleServers.length, 2);
        c.deleteServer(c.activeServerId!);
        expect(c.visibleServers.single.locked, true);
      },
      () => MockClient(
        (request) async => delayed ? pending.future : feed(request),
      ),
    );
  });

  test(
    'switching during a ping leaves the next scope and tunnel alone',
    () => http.runWithClient(() async {
      await c.importInput(first);
      final a = c.primarySub!;
      await c.importInput(second);
      final live = c.activeServerId;
      c.status = TunnelStatus.connected;
      c.selectSubscription(a.id);
      expect(c.activeServerId, live);
      expect(c.visibleServers.length, 36);
      c.status = TunnelStatus.disconnected;
      await c.importInput(pl);
      c.personalProfiles.single.pingMs = 7;
      c.selectSubscription(a.id);
      for (final s in c.visibleServers) {
        s.pingMs = 9;
      }
      c.servers = c.servers
          .map(
            (s) => s.group == a.name
                ? ServerNode.fromJson({...s.toJson(), 'isDemo': true})
                : s,
          )
          .toList();
      final probe = c.pingAll();
      final manual = c.personalProfiles.single;
      c.selectServer(manual.id);
      await probe;
      expect(c.visibleServers.single, manual);
      expect(manual.pingMs, 7);
      expect(c.activeServerId, manual.id);
    }, () => MockClient((request) async => feed(request))),
  );
}
