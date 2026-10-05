import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Auth JWT lives only in encrypted storage (Android Keystore / iOS Keychain).
///
/// Older builds also copied the token into SharedPreferences so Auto Backup
/// could restore a session. That copy is removed on the next read or sign-out.
class SessionStorage {
  SessionStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                resetOnError: true,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock,
              ),
            );

  final FlutterSecureStorage _storage;

  static const _tokenKey = 'vl_auth_token';
  static const _uidKey = 'vl_user_uid';
  static const _legacyTokenKey = 'vl_auth_token_backup';
  static const _legacyUidKey = 'vl_user_uid_backup';
  static const _legacySavedAtKey = 'vl_auth_saved_at_ms';

  Future<String?> readToken() async {
    await _dropLegacyMirror();
    final secure = await _storage.read(key: _tokenKey);
    if (secure == null || secure.isEmpty) return null;
    return secure;
  }

  Future<String?> readUid() async {
    await _dropLegacyMirror();
    final secure = await _storage.read(key: _uidKey);
    if (secure == null || secure.isEmpty) return null;
    return secure;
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
    await _dropLegacyMirror();
  }

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _uidKey);
    await _storage.delete(key: 'vl_session_id');
    await _dropLegacyMirror();
  }

  Future<void> _dropLegacyMirror() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacyTokenKey);
    await prefs.remove(_legacyUidKey);
    await prefs.remove(_legacySavedAtKey);
  }
}
