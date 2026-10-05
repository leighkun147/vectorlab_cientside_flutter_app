import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/api_config.dart';

/// Result of [UiConfigService.loadVersionedConfig].
class UiConfigLoadResult {
  const UiConfigLoadResult({
    required this.payload,
    required this.version,
    required this.source,
  });

  final Map<String, dynamic> payload;
  final int version;
  final String source;
}

/// Flutter port of TMA `uiConfigService.js`.
///
/// Handshake: `GET /api/ui-version` → if local version matches, use SharedPreferences.
/// Else: Worker `GET /api/ui-config/:type?v=N` (R2 proxy) → CDN `{prefix}-v{N}.json`.
/// No hardcoded catalog shells.
class UiConfigService {
  UiConfigService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const cacheKeyChapters = 'chapters';
  static const cacheKeyExamsCatalog = 'exams_catalog';

  static const _versionFields = <String, String>{
    cacheKeyChapters: 'chapters_version',
    cacheKeyExamsCatalog: 'exams_catalog_version',
  };

  static const _r2Prefixes = <String, String>{
    cacheKeyChapters: 'chapters',
    cacheKeyExamsCatalog: 'exams-catalog',
  };

  Map<String, dynamic>? _handshakeCache;
  Future<Map<String, dynamic>>? _handshakePromise;

  Future<Map<String, dynamic>> fetchUiVersions({bool force = false}) async {
    if (!force && _handshakeCache != null) return _handshakeCache!;
    if (!force && _handshakePromise != null) return _handshakePromise!;

    final pending = () async {
      final uri = Uri.parse(
        '${ApiConfig.apiBaseUrl.replaceAll(RegExp(r'/$'), '')}/api/ui-version',
      );
      final res = await _client.get(uri);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('UI version handshake failed (${res.statusCode})');
      }
      final data = jsonDecode(res.body);
      if (data is! Map) {
        throw StateError('UI version handshake returned invalid JSON');
      }
      final map = Map<String, dynamic>.from(data);
      _handshakeCache = map;
      return map;
    }();

    _handshakePromise = pending;
    try {
      return await pending;
    } catch (_) {
      _handshakePromise = null;
      rethrow;
    }
  }

  void invalidateHandshake() {
    _handshakePromise = null;
    _handshakeCache = null;
  }

  /// Same contract as TMA `loadVersionedConfig`.
  Future<UiConfigLoadResult> loadVersionedConfig({
    required String cacheKey,
    String? r2Prefix,
    String? versionField,
    bool forceRefresh = false,
  }) async {
    final field = versionField ?? _versionFields[cacheKey];
    if (field == null) {
      throw StateError('Unknown cacheKey "$cacheKey"');
    }
    final prefix = r2Prefix ?? _r2Prefixes[cacheKey] ?? cacheKey;

    if (forceRefresh) {
      invalidateHandshake();
      await clearLocalCache(cacheKey);
    }

    final local = await _readLocalCache(cacheKey);

    try {
      final versions = await fetchUiVersions(force: forceRefresh);
      final serverVerRaw = versions[field];
      if (serverVerRaw == null) {
        throw StateError('Server did not return $field');
      }
      final serverVer = parseVersion('$serverVerRaw');
      if (serverVer <= 0) {
        throw StateError('Server returned invalid $field ($serverVerRaw)');
      }

      if (!forceRefresh &&
          local.version == serverVer &&
          isUsablePayload(cacheKey, local.payload)) {
        debugPrint(
          '[VL] ui-config $cacheKey cache hit v=$serverVer',
        );
        return UiConfigLoadResult(
          payload: local.payload!,
          version: serverVer,
          source: 'localStorage',
        );
      }

      final payload = await _fetchConfigPayload(cacheKey, prefix, serverVer);
      if (!isUsablePayload(cacheKey, payload)) {
        throw StateError('Fetched $cacheKey payload is empty or malformed');
      }
      await _writeLocalCache(cacheKey, serverVer, payload);
      debugPrint(
        '[VL] ui-config $cacheKey fetched v=$serverVer source=r2-or-worker',
      );
      return UiConfigLoadResult(
        payload: payload,
        version: serverVer,
        source: 'r2-or-worker',
      );
    } catch (err) {
      if (isUsablePayload(cacheKey, local.payload)) {
        debugPrint(
          '[VL] ui-config $cacheKey stale-cache fallback v=${local.version} ($err)',
        );
        return UiConfigLoadResult(
          payload: local.payload!,
          version: local.version,
          source: 'localStorage-fallback',
        );
      }
      debugPrint('[VL] ui-config $cacheKey FAILED: $err');
      rethrow;
    }
  }

  Future<void> clearLocalCache(String cacheKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('${cacheKey}_version');
    await prefs.remove('${cacheKey}_cache');
  }

  bool isUsablePayload(String cacheKey, Map<String, dynamic>? payload) {
    if (payload == null || payload.isEmpty) return false;
    if (cacheKey == cacheKeyExamsCatalog) {
      // v2 model_exams_structure: { version, grades: [...] }
      final grades = payload['grades'];
      if (grades is List && grades.isNotEmpty) return true;
      // Legacy flat categories list
      final cats = payload['categories'];
      if (cats is List && cats.isNotEmpty) return true;
      // Legacy folder → files map
      return payload.values.any(
        (v) => v is List && v.every((f) => f is String),
      );
    }
    // chapters: Grade → Subject tree (current) OR legacy subject_grade keys
    if (payload.keys.any(
      (k) =>
          RegExp(r'^Grade\s+\d+$', caseSensitive: false).hasMatch(k) ||
          RegExp(r'^\d{1,2}$').hasMatch(k),
    )) {
      return true;
    }
    return payload.keys.any((k) => RegExp(r'_\d{2}$').hasMatch(k));
  }

  static int parseVersion(String? value) {
    if (value == null || value.isEmpty) return 0;
    final legacy = RegExp(r'^v(\d+)$', caseSensitive: false).firstMatch(value);
    if (legacy != null) return int.tryParse(legacy.group(1)!) ?? 0;
    return int.tryParse(value.trim()) ?? 0;
  }

  Future<({int version, Map<String, dynamic>? payload})> _readLocalCache(
    String cacheKey,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final version = parseVersion(prefs.getString('${cacheKey}_version'));
    Map<String, dynamic>? payload;
    try {
      final raw = prefs.getString('${cacheKey}_cache');
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          payload = Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}
    return (version: version, payload: payload);
  }

  Future<void> _writeLocalCache(
    String cacheKey,
    int version,
    Map<String, dynamic> payload,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${cacheKey}_version', '$version');
    await prefs.setString('${cacheKey}_cache', jsonEncode(payload));
  }

  Future<Map<String, dynamic>> _fetchConfigPayload(
    String cacheKey,
    String r2Prefix,
    int serverVer,
  ) async {
    // Prefer Worker proxy (reads R2) — public CDN custom domain often fails DNS.
    Object? workerErr;
    try {
      return await _fetchFromWorkerProxy(cacheKey, serverVer);
    } catch (e) {
      workerErr = e;
    }
    try {
      return await _fetchFromCdn(r2Prefix, serverVer);
    } catch (cdnErr) {
      throw StateError(
        'Could not load $cacheKey from Worker or CDN: '
        'worker=$workerErr; cdn=$cdnErr',
      );
    }
  }

  Future<Map<String, dynamic>> _fetchFromWorkerProxy(
    String cacheKey,
    int serverVer,
  ) async {
    final type = cacheKey; // chapters | exams_catalog
    final base = ApiConfig.apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse(
      '$base/api/ui-config/${Uri.encodeComponent(type)}?v=$serverVer',
    );
    final res = await _client.get(uri);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError(
        'Worker ui-config/$type failed (${res.statusCode})',
      );
    }
    final body = jsonDecode(res.body);
    if (body is! Map) {
      throw StateError('Worker ui-config/$type returned invalid JSON');
    }
    final map = Map<String, dynamic>.from(body);
    final payload = map['payload'];
    if (payload is Map<String, dynamic>) return payload;
    if (payload is Map) return Map<String, dynamic>.from(payload);
    throw StateError(
      'Worker ui-config/$type missing payload '
      '(source=${map['source'] ?? 'unknown'})',
    );
  }

  Future<Map<String, dynamic>> _fetchFromCdn(
    String r2Prefix,
    int serverVer,
  ) async {
    final cdn = ApiConfig.uiConfigCdnUrl.replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse('$cdn/$r2Prefix-v$serverVer.json');
    final res = await _client.get(uri);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError(
        'CDN $r2Prefix-v$serverVer.json failed (${res.statusCode})',
      );
    }
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw StateError('CDN $r2Prefix-v$serverVer.json returned invalid JSON');
  }
}

/// Shared singleton used by Study + Exams (one handshake for both).
final uiConfigService = UiConfigService();
