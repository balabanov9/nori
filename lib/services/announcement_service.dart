import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_status_bridge.dart';
import 'smart_http_stub.dart'
    if (dart.library.io) 'smart_http_io.dart' as smart_http;

class ServiceAnnouncement {
  const ServiceAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    required this.severity,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String severity; // info | warn | critical
  final DateTime createdAt;

  factory ServiceAnnouncement.fromJson(Map<String, dynamic> j) => ServiceAnnouncement(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        body: (j['body'] ?? '').toString(),
        severity: (j['severity'] ?? 'info').toString(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          ((j['createdAt'] as num?)?.toInt() ?? 0) * 1000,
        ),
      );
}

class AnnouncementService extends ChangeNotifier {
  AnnouncementService._();
  static final instance = AnnouncementService._();

  static const String endpoint = 'https://updates.edgegrid.online/api/announcements';
  static const String _prefEnabled = 'floz_push_enabled_v1';
  static const String _prefSeen = 'floz_seen_ann_v1';

  bool enabled = true;
  Set<String> _seenIds = {};
  DateTime? _lastFetch;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(_prefEnabled) ?? true;
      _seenIds = (prefs.getStringList(_prefSeen) ?? const []).toSet();
    } catch (_) {}
    await NativeStatusBridge.setPushEnabled(enabled);
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    enabled = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefEnabled, value);
    } catch (_) {}
    await NativeStatusBridge.setPushEnabled(value);
  }

  Future<void> markSeen(String id) async {
    if (id.isEmpty) return;
    _seenIds.add(id);
    if (_seenIds.length > 60) {
      _seenIds = _seenIds.toList().sublist(_seenIds.length - 60).toSet();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefSeen, _seenIds.toList());
    } catch (_) {}
    await NativeStatusBridge.markAnnouncementSeen(id);
  }

  /// Checks for the newest unread active maintenance announcement.
  /// Silently returns null if unreachable or disabled.
  Future<ServiceAnnouncement?> fetchUnread({bool force = false}) async {
    await init();
    if (!enabled) return null;
    final now = DateTime.now();
    if (!force &&
        _lastFetch != null &&
        now.difference(_lastFetch!) < const Duration(minutes: 2)) {
      return null;
    }
    _lastFetch = now;
    try {
      final raw = await smart_http.smartGetStringImpl(endpoint, timeout: const Duration(seconds: 7));
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return null;
      final list = map['announcements'];
      if (list is! List) return null;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final ann = ServiceAnnouncement.fromJson(item);
        if (ann.id.isNotEmpty && ann.title.isNotEmpty && !_seenIds.contains(ann.id)) {
          return ann;
        }
      }
    } catch (_) {}
    return null;
  }
}
