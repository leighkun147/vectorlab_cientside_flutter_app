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

  Future<void> enqueue(Map<String, dynamic> session) async {
    final list = await load();
    final id = session['sessionId']?.toString();
    list.removeWhere((e) => e['sessionId']?.toString() == id);
    list.add(session);
    await save(list);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
