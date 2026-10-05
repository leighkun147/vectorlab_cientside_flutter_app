import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists auth JWT across cold starts.
///
/// Primary: [FlutterSecureStorage] (Keystore / Keychain).
/// Mirror: SharedPreferences so Android Auto Backup / “Keep app data” can
/// restore the session after uninstall → reinstall (Keystore does not survive).
class SessionStorage {
  SessionStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                // Broken Keystore after restore → clear secure prefs, fall back
                // to SharedPreferences mirror below.
                resetOnError: true,
              ),
              iOptions: IOSOptions(
                // Survives uninstall/reinstall on iOS when Keychain is kept.
                accessibility: KeychainAccessibility.first_unlock,
              ),
            );

  final FlutterSecureStorage _storage;

  static const _tokenKey = 'vl_auth_token';
  static const _uidKey = 'vl_user_uid';
  /// Backup keys — included in Android Auto Backup (plain SharedPreferences).
  static const _prefsTokenKey = 'vl_auth_token_backup';
  static const _prefsUidKey = 'vl_user_uid_backup';
  static const _prefsSavedAtKey = 'vl_auth_saved_at_ms';

  /// Soft client floor: refuse restoring a mirrored session older than 30 days
  /// even if the JWT string is still present (server exp is the hard gate).
  static const maxMirrorAge = Duration(days: 30);

  Future<String?> readToken() async {
    final secure = await _storage.read(key: _tokenKey);
    if (secure != null && secure.isNotEmpty) return secure;

    final prefs = await SharedPreferences.getInstance();
    final mirror = prefs.getString(_prefsTokenKey);
    if (mirror == null || mirror.isEmpty) return null;
    if (!_mirrorStillFresh(prefs)) {
      await _clearMirror(prefs);
      return null;
    }

    // Rehydrate secure storage after backup / keep-data restore.
    final uid = prefs.getString(_prefsUidKey);
    try {
      await _storage.write(key: _tokenKey, value: mirror);
      if (uid != null && uid.isNotEmpty) {
        await _storage.write(key: _uidKey, value: uid);
      }
    } catch (_) {
      // Mirror alone is enough to sign the user back in this launch.
    }
    return mirror;
  }

  Future<String?> readUid() async {
    final secure = await _storage.read(key: _uidKey);
    if (secure != null && secure.isNotEmpty) return secure;

    final prefs = await SharedPreferences.getInstance();
    if (!_mirrorStillFresh(prefs)) return null;
    final uid = prefs.getString(_prefsUidKey);
    return (uid != null && uid.isNotEmpty) ? uid : null;
  }

  Future<void> saveSession({
    required String token,
    String? uid,
  }) async {
    await _storage.write(key: _tokenKey, value: token);
    if (uid != null && uid.isNotEmpty) {
      await _storage.write(key: _uidKey, value: uid);
    } else {
      await _storage.delete(key: _uidKey);
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsTokenKey, token);
    if (uid != null && uid.isNotEmpty) {
      await prefs.setString(_prefsUidKey, uid);
    } else {
      await prefs.remove(_prefsUidKey);
    }
    await prefs.setInt(_prefsSavedAtKey, DateTime.now().millisecondsSinceEpoch);
  }

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _uidKey);
    // Legacy single-seat key — drop if present from older installs.
    await _storage.delete(key: 'vl_session_id');
    final prefs = await SharedPreferences.getInstance();
    await _clearMirror(prefs);
  }

  bool _mirrorStillFresh(SharedPreferences prefs) {
    final savedAt = prefs.getInt(_prefsSavedAtKey);
    if (savedAt == null) {
      // Legacy mirror without timestamp — still usable until JWT expires.
      return prefs.getString(_prefsTokenKey)?.isNotEmpty == true;
    }
    final age = DateTime.now().millisecondsSinceEpoch - savedAt;
    return age >= 0 && age <= maxMirrorAge.inMilliseconds;
  }

  Future<void> _clearMirror(SharedPreferences prefs) async {
    await prefs.remove(_prefsTokenKey);
    await prefs.remove(_prefsUidKey);
    await prefs.remove(_prefsSavedAtKey);
  }
}
