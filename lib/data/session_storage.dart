import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists session JWT — mirrors TMA zustand authToken, but hardware-backed.
class SessionStorage {
  SessionStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static const _tokenKey = 'vl_auth_token';
  static const _uidKey = 'vl_user_uid';
  static const _sessionIdKey = 'vl_session_id';

  Future<String?> readToken() => _storage.read(key: _tokenKey);
  Future<String?> readUid() => _storage.read(key: _uidKey);
  Future<String?> readSessionId() => _storage.read(key: _sessionIdKey);

  Future<void> saveSession({
    required String token,
    String? uid,
    String? sessionId,
  }) async {
    await _storage.write(key: _tokenKey, value: token);
    if (uid != null) await _storage.write(key: _uidKey, value: uid);
    if (sessionId != null) {
      await _storage.write(key: _sessionIdKey, value: sessionId);
    }
  }

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _uidKey);
    await _storage.delete(key: _sessionIdKey);
  }
}
