import 'dart:convert';
import 'dart:math';

import 'device_vault.dart';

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

  // Plain profiles remain readable if the device key becomes unavailable.
  static Future<String> _pack(
    List<Map<String, dynamic>> rows,
    String purpose,
  ) async {
    final private = <Map<String, dynamic>>[];
    final mixed = <Object>[];
    for (final row in rows) {
      if (row['locked'] == true) {
        mixed.add(private.length);
        private.add(row);
      } else {
        mixed.add(row);
      }
    }
    if (private.isEmpty) return jsonEncode(mixed);
    return jsonEncode({
      'order': mixed,
      'sealed': await DeviceVault.seal(jsonEncode(private), purpose),
    });
  }

  static Future<List<dynamic>> _unpack(String raw, String purpose) async {
    final data = jsonDecode(raw);
    if (data is List) return data;
    final private =
        jsonDecode(await DeviceVault.open(data['sealed'], purpose)) as List;
    return [
      for (final item in data['order'])
        if (item is int) private[item] else item,
    ];
  }

  static String generateHwid() {
    final rng = Random.secure();
    String hex(int n) =>
        List.generate(n, (_) => rng.nextInt(16).toRadixString(16)).join();
    return 'NORI-${hex(4)}-${hex(4)}-${hex(4)}-${hex(4)}'.toUpperCase();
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

    final servers = (await _unpack(
      rawServers,
      _kServers,
    )).map((e) => ServerNode.fromJson(e as Map<String, dynamic>)).toList();
    final rawSubs = prefs.getString(_kSubs);
    final subs = rawSubs == null
        ? <SubscriptionInfo>[]
        : (await _unpack(rawSubs, _kSubs))
              .map((e) => SubscriptionInfo.fromJson(e as Map<String, dynamic>))
              .toList();
    final rawSettings = prefs.getString(_kSettings);
    final settings = rawSettings == null
        ? FlozSettings()
        : FlozSettings.fromJson(
            jsonDecode(rawSettings) as Map<String, dynamic>,
          );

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
    final packed = await Future.wait([
      _pack(servers.map((e) => e.toJson()).toList(), _kServers),
      _pack(subscriptions.map((e) => e.toJson()).toList(), _kSubs),
    ]);
    if (!await prefs.setString(_kServers, packed.first) ||
        !await prefs.setString(_kSubs, packed.last)) {
      throw StateError('Не удалось сохранить профили');
    }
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
