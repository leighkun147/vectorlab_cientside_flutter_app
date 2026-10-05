/// Device copy of the pending profile. Replaces Telegram Cloud Storage.
///
/// Keyed by `telegram_{id}` so two accounts on one phone do not mix.
/// The Worker never reads this blob. `POST /api/profile/sync` is the only
/// users UPDATE, same payload the Mini App sends.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'credit_wallet.dart';

class LocalProfileStore {
  static String keyFor(String uid) => 'vl_prof_local_v1_$uid';

  Future<void> loadInto(CreditWallet wallet, String uid) async {
    if (uid.isEmpty) {
      wallet.resetMemory();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(uid));
    if (raw == null || raw.isEmpty) {
      wallet.resetMemory();
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        wallet.loadFromJson(Map<String, dynamic>.from(decoded));
        return;
      }
    } catch (_) {}
    wallet.resetMemory();
  }

  Future<void> save(CreditWallet wallet, String uid) async {
    if (uid.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyFor(uid), jsonEncode(wallet.toJson()));
  }
}
