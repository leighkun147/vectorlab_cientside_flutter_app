import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Offline queue for study/exam session completes — mirrors TMA `sessionBuffer.js`.
class SessionPendingQueue {
  static const _key = 'vl_pending_sessions_v1';
  static const _max = 20;

  Future<List<Map<String, dynamic>>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> save(List<Map<String, dynamic>> sessions) async {
    final prefs = await SharedPreferences.getInstance();
    final clipped =
        sessions.length > _max ? sessions.sublist(sessions.length - _max) : sessions;
    await prefs.setString(_key, jsonEncode(clipped));
  }

  Future<void> enqueue(Map<String, dynamic> session, {String? uid}) async {
    if (uid == null || uid.isEmpty) return;
    final entry = Map<String, dynamic>.from(session);
    entry['_uid'] = uid;
    final list = await load();
    final id = entry['sessionId']?.toString();
    list.removeWhere((e) => e['sessionId']?.toString() == id);
    list.add(entry);
    await save(list);
  }

  /// Rows stamped for this account. Unstamped rows are never returned.
  Future<List<Map<String, dynamic>>> loadForUid(String? uid) async {
    if (uid == null || uid.isEmpty) return [];
    final list = await load();
    return list.where((e) => e['_uid']?.toString() == uid).toList();
  }

  /// Remove one account's rows. Other accounts stay on disk.
  Future<void> removeForUid(String uid) async {
    if (uid.isEmpty) return;
    final list = await load();
    final kept = list.where((e) => e['_uid']?.toString() != uid).toList();
    if (kept.length == list.length) return;
    await save(kept);
  }

  /// Drop rows with no account stamp so the next login cannot claim them.
  Future<void> dropUnstamped() async {
    final list = await load();
    final kept = list.where((e) {
      final owner = e['_uid']?.toString();
      return owner != null && owner.isNotEmpty;
    }).toList();
    if (kept.length == list.length) return;
    await save(kept);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
