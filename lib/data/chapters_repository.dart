import '../models/study_models.dart';
import 'ui_config_service.dart';

/// Mirrors TMA `useChapters` — versioned `chapters` via Worker/R2, no asset shell.
class ChaptersRepository {
  ChaptersRepository({UiConfigService? uiConfig})
      : _ui = uiConfig ?? uiConfigService;

  final UiConfigService _ui;
  Map<String, dynamic>? _raw;
  int? version;

  Future<void> load({bool forceRefresh = false}) async {
    if (!forceRefresh && _raw != null && _ui.isUsablePayload(
          UiConfigService.cacheKeyChapters,
          _raw,
        )) {
      return;
    }

    final result = await _ui.loadVersionedConfig(
      cacheKey: UiConfigService.cacheKeyChapters,
      r2Prefix: 'chapters',
      forceRefresh: forceRefresh,
    );
    _raw = result.payload;
    version = result.version;
  }

  /// Drop in-memory + SharedPreferences so the next load re-handshakes.
  Future<void> clearLocalCache() async {
    _raw = null;
    version = null;
    await _ui.clearLocalCache(UiConfigService.cacheKeyChapters);
    _ui.invalidateHandshake();
  }

  void invalidateMemory() => _raw = null;

  List<int> grades() {
    final data = _raw;
    if (data == null) return const [];
    final grades = <int>{};
    for (final key in data.keys) {
      final parts = key.split('_');
      final g = int.tryParse(parts.last);
      if (g != null) grades.add(g);
    }
    final list = grades.toList()..sort();
    return list;
  }

  List<SubjectInfo> subjectsForGrade(int grade) {
    final data = _raw;
    if (data == null) return const [];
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
        if (value is List) return sum + value.length;
        return sum;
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
    final fullKey = '${subjectKey}_${grade.toString().padLeft(2, '0')}';
    final rawUnits = data[fullKey];
    if (rawUnits is! Map) return const [];
    final units = Map<String, dynamic>.from(rawUnits);

    return units.entries.map((e) {
      final topics = (e.value as List<dynamic>? ?? const [])
          .map((t) => t.toString())
          .toList();
      return ChapterUnit(title: e.key, topics: topics);
    }).toList();
  }
}
