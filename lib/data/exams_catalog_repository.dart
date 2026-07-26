import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/api_config.dart';

class ExamBundleInfo {
  const ExamBundleInfo({
    required this.id,
    required this.title,
    required this.questionCount,
    this.folder = '',
    this.filename = '',
  });

  final String id;
  final String title;
  final int questionCount;
  final String folder;
  final String filename;

  factory ExamBundleInfo.fromJson(Map<String, dynamic> json) {
    return ExamBundleInfo(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Exam').toString(),
      questionCount: int.tryParse('${json['questionCount'] ?? 0}') ?? 0,
      folder: (json['folder'] ?? '').toString(),
      filename: (json['filename'] ?? '').toString(),
    );
  }
}

class ExamCategory {
  const ExamCategory({
    required this.key,
    required this.label,
    required this.desc,
    required this.bundles,
  });

  final String key;
  final String label;
  final String desc;
  final List<ExamBundleInfo> bundles;

  factory ExamCategory.fromJson(Map<String, dynamic> json) {
    final bundles = (json['bundles'] as List? ?? [])
        .whereType<Map>()
        .map((e) => ExamBundleInfo.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return ExamCategory(
      key: (json['key'] ?? '').toString(),
      label: (json['label'] ?? json['key'] ?? '').toString(),
      desc: (json['desc'] ?? '').toString(),
      bundles: bundles,
    );
  }
}

/// Mirrors TMA `uiConfigService.loadVersionedConfig` for `exams_catalog`.
class ExamsCatalogRepository {
  ExamsCatalogRepository({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  List<ExamCategory>? _memory;

  static const _versionKey = 'exams_catalog_version';
  static const _cacheKey = 'exams_catalog_cache';

  Future<List<ExamCategory>> load({bool forceRefresh = false}) async {
    if (!forceRefresh && _memory != null && _memory!.isNotEmpty) {
      return _memory!;
    }

    final prefs = await SharedPreferences.getInstance();
    final localVer = _parseVersion(prefs.getString(_versionKey));
    Map<String, dynamic>? localPayload;
    try {
      final raw = prefs.getString(_cacheKey);
      if (raw != null) {
        localPayload = jsonDecode(raw) as Map<String, dynamic>;
      }
    } catch (_) {}

    try {
      final versions = await _fetchUiVersions();
      final serverVer = _parseVersion('${versions['exams_catalog_version']}');
      if (serverVer <= 0) {
        throw StateError('Server did not return exams_catalog_version');
      }

      if (!forceRefresh &&
          localVer == serverVer &&
          _isUsable(localPayload)) {
        _memory = _parse(localPayload!);
        return _memory!;
      }

      final payload = await _fetchConfigPayload(serverVer);
      if (!_isUsable(payload)) {
        throw StateError('Fetched exams_catalog payload is empty');
      }
      await prefs.setString(_versionKey, '$serverVer');
      await prefs.setString(_cacheKey, jsonEncode(payload));
      _memory = _parse(payload);
      return _memory!;
    } catch (_) {
      if (_isUsable(localPayload)) {
        _memory = _parse(localPayload!);
        return _memory!;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _fetchUiVersions() async {
    final uri = Uri.parse(
      '${ApiConfig.apiBaseUrl.replaceAll(RegExp(r'/$'), '')}/api/ui-version',
    );
    final res = await _client.get(uri);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('UI version handshake failed (${res.statusCode})');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _fetchConfigPayload(int serverVer) async {
    final base = ApiConfig.apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    // Prefer Worker proxy (same as TMA) — CDN custom domain often fails.
    final proxy = Uri.parse(
      '$base/api/ui-config/exams_catalog?v=$serverVer',
    );
    try {
      final res = await _client.get(proxy);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final payload = body['payload'];
        if (payload is Map<String, dynamic>) return payload;
        if (payload is Map) return Map<String, dynamic>.from(payload);
        // Worker empty miss returns `{ items: [] }` without payload — do not
        // silently fall through to a dead CDN.
        throw StateError(
          'Worker ui-config/exams_catalog missing payload '
          '(source=${body['source'] ?? 'unknown'})',
        );
      }
      throw StateError(
        'Worker ui-config/exams_catalog failed (${res.statusCode})',
      );
    } catch (e) {
      if (e is StateError) rethrow;
      // Network error on proxy — try CDN once, then fail clearly.
    }

    final cdn = Uri.parse(
      '${ApiConfig.uiConfigCdnUrl.replaceAll(RegExp(r'/$'), '')}/exams-catalog-v$serverVer.json',
    );
    try {
      final res = await _client.get(cdn);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('CDN exams catalog failed (${res.statusCode})');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      throw StateError('CDN exams catalog returned invalid JSON');
    } catch (e) {
      throw StateError(
        'Could not load exams_catalog from Worker or CDN: $e',
      );
    }
  }

  bool _isUsable(Map<String, dynamic>? payload) {
    if (payload == null) return false;
    final cats = payload['categories'];
    return cats is List && cats.isNotEmpty;
  }

  int _parseVersion(String? value) {
    if (value == null || value.isEmpty) return 0;
    final legacy = RegExp(r'^v(\d+)$', caseSensitive: false).firstMatch(value);
    if (legacy != null) return int.tryParse(legacy.group(1)!) ?? 0;
    return int.tryParse(value.trim()) ?? 0;
  }

  List<ExamCategory> _parse(Map<String, dynamic> data) {
    final cats = data['categories'];
    if (cats is! List) return const [];
    return cats
        .whereType<Map>()
        .map((e) => ExamCategory.fromJson(Map<String, dynamic>.from(e)))
        .where((c) => c.key.isNotEmpty)
        .toList();
  }

  void invalidateMemory() => _memory = null;

  /// Drop memory + SharedPreferences so the next load re-downloads.
  Future<void> clearLocalCache() async {
    _memory = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_versionKey);
    await prefs.remove(_cacheKey);
  }
}
