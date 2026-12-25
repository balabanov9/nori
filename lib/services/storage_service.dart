import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/floz_models.dart';

class StorageSnapshot {
  StorageSnapshot({
    required this.servers,
    required this.subscriptions,
    required this.activeId,
    required this.mode,
    required this.settings,
    required this.hwid,
    this.customXrayJson,
  });

  final List<ServerNode> servers;
  final List<SubscriptionInfo> subscriptions;
  final String? activeId;
  final RoutingMode mode;
  final FlozSettings settings;
  final String hwid;
  final String? customXrayJson;
}

class StorageService {
  static const _kServers = 'floz_servers_v1';
  static const _kSubs = 'floz_subs_v1';
  static const _kActive = 'floz_active_v1';
  static const _kMode = 'floz_mode_v1';
  static const _kSettings = 'floz_settings_v1';
  static const _kHwid = 'floz_hwid_v1';
  static const _kCustomXray = 'floz_custom_xray_v1';

  static String generateHwid() {
    final rng = Random.secure();
    String hex(int n) =>
        List.generate(n, (_) => rng.nextInt(16).toRadixString(16)).join();
    return 'FLOZ-${hex(4)}-${hex(4)}-${hex(4)}-${hex(4)}'.toUpperCase();
  }

  Future<StorageSnapshot> loadOrCreate() async {
    final prefs = await SharedPreferences.getInstance();
    var hwid = prefs.getString(_kHwid);
    if (hwid == null || hwid.isEmpty) {
      hwid = generateHwid();
      await prefs.setString(_kHwid, hwid);
    }

    final customXray = prefs.getString(_kCustomXray);
    final rawServers = prefs.getString(_kServers);
    if (rawServers == null) {
      return StorageSnapshot(
        servers: [],
        subscriptions: [],
        activeId: null,
        mode: RoutingMode.rule,
        settings: FlozSettings(),
        hwid: hwid,
        customXrayJson: customXray,
      );
    }

    final servers = (jsonDecode(rawServers) as List<dynamic>)
        .map((e) => ServerNode.fromJson(e as Map<String, dynamic>))
        .toList();
    final rawSubs = prefs.getString(_kSubs);
    final subs = rawSubs == null
        ? <SubscriptionInfo>[]
        : (jsonDecode(rawSubs) as List<dynamic>)
            .map((e) => SubscriptionInfo.fromJson(e as Map<String, dynamic>))
            .toList();
    final rawSettings = prefs.getString(_kSettings);
    final settings = rawSettings == null
        ? FlozSettings()
        : FlozSettings.fromJson(jsonDecode(rawSettings) as Map<String, dynamic>);

    return StorageSnapshot(
      servers: servers,
      subscriptions: subs,
      activeId: prefs.getString(_kActive),
      mode: RoutingMode.fromString(prefs.getString(_kMode) ?? 'rule'),
      settings: settings,
      hwid: hwid,
      customXrayJson: customXray,
    );
  }

  Future<void> saveCustomXray(String? json) async {
    final prefs = await SharedPreferences.getInstance();
    if (json == null || json.trim().isEmpty) {
      await prefs.remove(_kCustomXray);
    } else {
      await prefs.setString(_kCustomXray, json);
    }
  }

  Future<void> save({
    required List<ServerNode> servers,
    required List<SubscriptionInfo> subscriptions,
    required String? activeId,
    required RoutingMode mode,
    required FlozSettings settings,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServers, jsonEncode(servers.map((e) => e.toJson()).toList()));
    await prefs.setString(_kSubs, jsonEncode(subscriptions.map((e) => e.toJson()).toList()));
    if (activeId != null) {
      await prefs.setString(_kActive, activeId);
    } else {
      await prefs.remove(_kActive);
    }
    await prefs.setString(_kMode, mode.name);
    await prefs.setString(_kSettings, jsonEncode(settings.toJson()));
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kServers);
    await prefs.remove(_kSubs);
    await prefs.remove(_kActive);
    await prefs.remove(_kMode);
    await prefs.remove(_kSettings);
    await prefs.remove(_kCustomXray);
  }
}
