import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/config/api_config.dart';
import '../models/study_models.dart';
import 'ui_config_service.dart';

/// Mirrors TMA `useChapters` + `uiCurriculum.js` — Grade→Subject tree (current)
/// and legacy flat `biology_12` keys.
class ChaptersRepository {
  ChaptersRepository({UiConfigService? uiConfig})
      : _ui = uiConfig ?? uiConfigService;

  final UiConfigService _ui;
  Map<String, dynamic>? _raw;
  int? version;

  static const _demoAssetPath = 'assets/data/chapters.json';

  Future<void> load({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _raw != null &&
        _ui.isUsablePayload(
          UiConfigService.cacheKeyChapters,
          _raw,
        )) {
      return;
    }

    try {
      final result = await _ui.loadVersionedConfig(
        cacheKey: UiConfigService.cacheKeyChapters,
        r2Prefix: 'chapters',
        forceRefresh: forceRefresh,
      );
      _raw = result.payload;
      version = result.version;
      return;
    } catch (e) {
      debugPrint('[VL] chapters ui-config failed: $e');
      if (await _loadDemoAsset()) return;
      rethrow;
    }
  }

  Future<bool> _loadDemoAsset() async {
    if (!ApiConfig.allowDemoPacks) return false;
    try {
      final raw = await rootBundle.loadString(_demoAssetPath);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      final map = Map<String, dynamic>.from(decoded);
      if (!_ui.isUsablePayload(UiConfigService.cacheKeyChapters, map)) {
        return false;
      }
      _raw = map;
      version = version ?? 1;
      debugPrint('[VL] chapters loaded from demo asset');
      return true;
    } catch (e) {
      debugPrint('[VL] chapters demo asset failed: $e');
      return false;
    }
  }

  /// Hydrate from TMA/Flutter boot `uiConfigs.chapters` (in-memory; no R2).
  void hydrateFromBoot(Map<String, dynamic>? chapters) {
    if (chapters == null ||
        !_ui.isUsablePayload(UiConfigService.cacheKeyChapters, chapters)) {
      return;
    }
    _raw = chapters;
    version = version ?? 1;
  }

  /// Drop in-memory + SharedPreferences so the next load re-handshakes.
  Future<void> clearLocalCache() async {
    _raw = null;
    version = null;
    await _ui.clearLocalCache(UiConfigService.cacheKeyChapters);
    _ui.invalidateHandshake();
  }

  void invalidateMemory() => _raw = null;

  /// Force-set payload (demo asset fallback).
  void hydrateRaw(Map<String, dynamic> chapters, {int ver = 1}) {
    if (!_ui.isUsablePayload(UiConfigService.cacheKeyChapters, chapters)) {
      return;
    }
    _raw = chapters;
    version = ver;
  }

  List<int> grades() {
    final data = _raw;
    if (data == null) return const [];
    final grades = <int>{};
    if (isGradeTreeChapters(data)) {
      for (final key in data.keys) {
        final g = parseGradeNumber(key);
        if (g != null) grades.add(g);
      }
    } else {
      for (final key in data.keys) {
        final parts = key.split('_');
        final g = int.tryParse(parts.last);
        if (g != null) grades.add(g);
      }
    }
    final list = grades.toList()..sort();
    return list;
  }

  List<SubjectInfo> subjectsForGrade(int grade) {
    final data = _raw;
    if (data == null) return const [];

    if (isGradeTreeChapters(data)) {
      final bucket = _gradeBucket(data, grade);
      if (bucket == null) return const [];
      final subjects = <SubjectInfo>[];
      for (final entry in bucket.entries) {
        final name = entry.key.toString();
        final key = normalizeSubjectKey(name);
        final units = _unitsFromSubject(entry.value, name);
        final subchapterCount =
            units.fold<int>(0, (sum, u) => sum + u.topics.length);
        subjects.add(
          SubjectInfo(
            key: key,
            fullKey: '${key}_${grade.toString().padLeft(2, '0')}',
            chapterCount: units.length,
            subchapterCount: subchapterCount,
          ),
        );
      }
      subjects.sort((a, b) => a.key.compareTo(b.key));
      return subjects;
    }

    final suffix = '_${grade.toString().padLeft(2, '0')}';
    final subjects = <SubjectInfo>[];

    for (final entry in data.entries) {
      final key = entry.key;
      if (!key.endsWith(suffix)) continue;
      final subjectKey = key.substring(0, key.length - suffix.length);
      final units = entry.value is Map
          ? Map<String, dynamic>.from(entry.value as Map)
          : <String, dynamic>{};
      final chapterCount = units.length;
      final subchapterCount = units.values.fold<int>(0, (sum, value) {
        return sum + _flatTopicCount(value);
      });
      subjects.add(
        SubjectInfo(
          key: subjectKey,
          fullKey: key,
          chapterCount: chapterCount,
          subchapterCount: subchapterCount,
        ),
      );
    }
    subjects.sort((a, b) => a.key.compareTo(b.key));
    return subjects;
  }

  List<ChapterUnit> chaptersFor(String subjectKey, int grade) {
    final data = _raw;
    if (data == null) return const [];
    final want = normalizeSubjectKey(subjectKey);

    if (isGradeTreeChapters(data)) {
      final bucket = _gradeBucket(data, grade);
      if (bucket == null) return const [];
      for (final entry in bucket.entries) {
        if (normalizeSubjectKey(entry.key.toString()) == want) {
          return _unitsFromSubject(entry.value, entry.key.toString());
        }
      }
      return const [];
    }

    final fullKey = '${want}_${grade.toString().padLeft(2, '0')}';
    dynamic rawUnits = data[fullKey];
    if (rawUnits == null) {
      final suffix = '_${grade.toString().padLeft(2, '0')}';
      for (final key in data.keys) {
        if (key.endsWith(suffix) &&
            normalizeSubjectKey(key.substring(0, key.length - suffix.length)) ==
                want) {
          rawUnits = data[key];
          break;
        }
      }
    }
    if (rawUnits is! Map) return const [];
    return _unitsFromSubject(rawUnits, want);
  }

  static Map<String, dynamic>? _gradeBucket(
    Map<String, dynamic> data,
    int grade,
  ) {
    final candidates = [
      'Grade $grade',
      '$grade',
      'grade $grade',
    ];
    for (final key in candidates) {
      final v = data[key];
      if (v is Map) return Map<String, dynamic>.from(v);
    }
    // Case-insensitive Grade N match
    for (final entry in data.entries) {
      if (parseGradeNumber(entry.key) == grade && entry.value is Map) {
        return Map<String, dynamic>.from(entry.value as Map);
      }
    }
    return null;
  }

  static List<ChapterUnit> _unitsFromSubject(dynamic subjectData, String label) {
    if (subjectData is List) {
      return subjectData
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .map(
            (name) => ChapterUnit(
              title: name,
              topics: [name],
              topicNodes: [
                TopicNode(
                  label: name,
                  isHub: false,
                  hasParentPack: true,
                ),
              ],
            ),
          )
          .toList();
    }
    if (subjectData is! Map) return const [];
    final units = Map<String, dynamic>.from(subjectData);
    return units.entries.map((e) {
      final nodes = nestedTopicsFromUnit(e.value);
      final flat = flattenTopicMap(e.value);
      return ChapterUnit(
        title: e.key.toString().isNotEmpty ? e.key.toString() : label,
        topics: flat,
        topicNodes: nodes,
      );
    }).toList();
  }

  /// TMA `isGradeTreeChapters`.
  static bool isGradeTreeChapters(Map<String, dynamic>? payload) {
    if (payload == null || payload.isEmpty) return false;
    return payload.keys.any(_isGradeBucketKey);
  }

  static bool _isGradeBucketKey(String key) {
    return RegExp(r'^Grade\s+\d+$', caseSensitive: false).hasMatch(key) ||
        RegExp(r'^\d{1,2}$').hasMatch(key);
  }

  /// TMA `parseGradeNumber`.
  static int? parseGradeNumber(String? key) {
    final m = RegExp(r'(?:grade\s*)?(\d{1,2})', caseSensitive: false)
        .firstMatch(key ?? '');
    if (m == null) return null;
    return int.tryParse(m.group(1)!);
  }

  /// TMA `normalizeSubjectKey`.
  static String normalizeSubjectKey(String raw) {
    final subj = raw.toLowerCase().trim();
    if (subj.contains('bio')) return 'biology';
    if (subj.contains('chem')) return 'chemistry';
    if (subj.contains('phys')) return 'physics';
    if (subj.contains('math')) return 'mathematics';
    if (subj.contains('econ')) return 'economics';
    if (subj.contains('hist')) return 'history';
    if (subj.contains('geo')) return 'geography';
    if (subj.contains('aptitude') || subj.contains('logic')) return 'aptitude';
    if (subj.contains('reading') && subj.contains('comprehension')) {
      return 'reading_comprehension';
    }
    if (subj.contains('eng') || subj.contains('sat')) return 'english';
    return subj.replaceAll(RegExp(r'\s+'), '_').isEmpty
        ? 'general'
        : subj.replaceAll(RegExp(r'\s+'), '_');
  }

  /// TMA `nestedTopicsFromUnit`.
  static List<TopicNode> nestedTopicsFromUnit(dynamic topics) {
    if (topics is List) {
      return topics
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .map(
            (label) => TopicNode(
              label: label,
              children: const [],
              electrons: const [],
              isHub: false,
              hasParentPack: true,
            ),
          )
          .toList();
    }
    if (topics is! Map) return const [];
    return topics.entries.map((entry) {
      final label = entry.key.toString();
      final nested = entry.value;
      final children = nested is List
          ? nested
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList()
          : <String>[];
      final uniqueChildren =
          children.where((c) => c != label).toList(growable: false);
      final isHub = uniqueChildren.isNotEmpty;
      return TopicNode(
        label: label,
        children: isHub ? children : const [],
        electrons: isHub ? uniqueChildren : const [],
        isHub: isHub,
        hasParentPack: isHub ? children.contains(label) : true,
      );
    }).toList();
  }

  /// TMA `flattenTopicMap`.
  static List<String> flattenTopicMap(dynamic topics) {
    if (topics is List) {
      return topics
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    if (topics is! Map) return const [];
    final out = <String>[];
    for (final entry in topics.entries) {
      final topic = entry.key.toString();
      final nested = entry.value;
      if (nested is List && nested.isNotEmpty) {
        for (final item in nested) {
          if (item is String && item.trim().isNotEmpty && !out.contains(item)) {
            out.add(item.trim());
          }
        }
      } else if (topic.isNotEmpty) {
        out.add(topic);
      }
    }
    return out;
  }

  static int _flatTopicCount(dynamic value) {
    if (value is List) return value.length;
    if (value is Map) return flattenTopicMap(value).length;
    return 0;
  }
}
