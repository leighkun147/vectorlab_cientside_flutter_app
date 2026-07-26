import 'ui_config_service.dart';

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

/// Mirrors TMA `useExamCatalog` — versioned `exams_catalog` via Worker/R2.
class ExamsCatalogRepository {
  ExamsCatalogRepository({UiConfigService? uiConfig})
      : _ui = uiConfig ?? uiConfigService;

  final UiConfigService _ui;
  List<ExamCategory>? _memory;
  int? version;

  Future<List<ExamCategory>> load({bool forceRefresh = false}) async {
    if (!forceRefresh && _memory != null && _memory!.isNotEmpty) {
      return _memory!;
    }

    final result = await _ui.loadVersionedConfig(
      cacheKey: UiConfigService.cacheKeyExamsCatalog,
      r2Prefix: 'exams-catalog',
      forceRefresh: forceRefresh,
    );
    _memory = _parse(result.payload);
    version = result.version;
    return _memory!;
  }

  void invalidateMemory() => _memory = null;

  /// Drop memory + SharedPreferences so the next load re-handshakes.
  Future<void> clearLocalCache() async {
    _memory = null;
    version = null;
    await _ui.clearLocalCache(UiConfigService.cacheKeyExamsCatalog);
    _ui.invalidateHandshake();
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
}
