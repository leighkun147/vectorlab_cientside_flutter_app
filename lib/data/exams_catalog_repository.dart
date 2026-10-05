import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/config/api_config.dart';
import 'ui_config_service.dart';

// Parse boot `model_exams_structure.json` (v2 tree + legacy flat map).
// Mirrors TMA `src/lib/examCatalog.js`.

const _examTypeOrder = [
  'semester_1_midterm',
  'semester_1_final',
  'semester_2_midterm',
  'semester_2_final',
  'matric_preparation',
  'past_year',
];

const _examTypeLabels = {
  'semester_1_midterm': 'First Semester · Mid Exam',
  'semester_1_final': 'First Semester · Final Exam',
  'semester_2_midterm': 'Second Semester · Mid Exam',
  'semester_2_final': 'Second Semester · Final Exam',
  'matric_preparation': 'Matric Preparation',
  'past_year': 'Past Year Exam',
};

const _examCardLabels = {
  'semester_1_midterm': 'First Semester Mid Exam',
  'semester_1_final': 'First Semester Final Exam',
  'semester_2_midterm': 'Second Semester Mid Exam',
  'semester_2_final': 'Second Semester Final Exam',
  'matric_preparation': 'Matric Preparation Exam',
};

const _startYearEc = 2025;

const _subjectStream = {
  'biology': 'natural',
  'chemistry': 'natural',
  'physics': 'natural',
  'economics': 'social',
  'geography': 'social',
  'history': 'social',
  'mathematics': 'core',
  'english': 'core',
  'reading_comprehension': 'core',
  'aptitude': 'core',
};

class ExamBundleInfo {
  const ExamBundleInfo({
    required this.id,
    required this.title,
    required this.questionCount,
    this.folder = '',
    this.filename = '',
    this.examType = '',
    this.shortTitle = '',
  });

  final String id;
  final String title;
  final int questionCount;
  final String folder;
  final String filename;
  final String examType;
  final String shortTitle;

  String get displayTitle =>
      shortTitle.isNotEmpty ? shortTitle : (title.isNotEmpty ? title : id);
}

class ExamBundleGroup {
  const ExamBundleGroup({
    required this.examType,
    required this.label,
    required this.bundles,
  });

  final String examType;
  final String label;
  final List<ExamBundleInfo> bundles;
}

class ExamSubject {
  const ExamSubject({
    required this.key,
    required this.label,
    required this.folder,
    required this.bundles,
    required this.bundleGroups,
  });

  final String key;
  final String label;
  final String folder;
  final List<ExamBundleInfo> bundles;
  final List<ExamBundleGroup> bundleGroups;
}

class ExamPastYear {
  const ExamPastYear({
    required this.key,
    required this.label,
    required this.stream,
    required this.r2Prefix,
    required this.subjects,
  });

  final String key;
  final String label;
  final String stream;
  final String r2Prefix;
  final List<ExamSubject> subjects;
}

class ExamSection {
  const ExamSection({
    required this.key,
    required this.label,
    this.layout,
    this.subjects = const [],
    this.years = const [],
  });

  final String key;
  final String label;
  final String? layout;
  final List<ExamSubject> subjects;
  final List<ExamPastYear> years;

  bool get isYearFirst => layout == 'year_first';
}

class ExamGrade {
  const ExamGrade({
    required this.key,
    required this.label,
    required this.gradeNum,
    required this.sections,
    required this.bundleCount,
  });

  final String key;
  final String label;
  final int? gradeNum;
  final List<ExamSection> sections;
  final int bundleCount;
}

/// Legacy flat category (kept for any callers still using categories shape).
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
}

class ExamsCatalogRepository {
  ExamsCatalogRepository({UiConfigService? uiConfig})
      : _ui = uiConfig ?? uiConfigService;

  final UiConfigService _ui;
  List<ExamGrade>? _memory;
  int? version;

  static const _demoAssetPath = 'assets/data/model_exams_structure.json';

  List<ExamGrade>? get memoryCache =>
      (_memory != null && _memory!.isNotEmpty) ? _memory : null;

  Future<List<ExamGrade>> load({bool forceRefresh = false}) async {
    if (!forceRefresh && _memory != null && _memory!.isNotEmpty) {
      return _memory!;
    }

    try {
      final result = await _ui.loadVersionedConfig(
        cacheKey: UiConfigService.cacheKeyExamsCatalog,
        r2Prefix: 'exams-catalog',
        forceRefresh: forceRefresh,
      );
      _memory = parseExamCatalog(result.payload);
      version = result.version;
      return _memory!;
    } catch (e) {
      debugPrint('[VL] exams ui-config failed: $e');
      final demo = await _loadDemoAsset();
      if (demo != null) return demo;
      rethrow;
    }
  }

  Future<List<ExamGrade>?> _loadDemoAsset() async {
    if (!ApiConfig.allowDemoPacks) return null;
    try {
      final raw = await rootBundle.loadString(_demoAssetPath);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final parsed = parseExamCatalog(map);
      if (parsed.isEmpty) return null;
      _memory = parsed;
      version = version ?? 1;
      debugPrint('[VL] exams catalog loaded from demo asset (${parsed.length} grades)');
      return parsed;
    } catch (e) {
      debugPrint('[VL] exams demo asset failed: $e');
      return null;
    }
  }

  void hydrateFromBoot(Map<String, dynamic>? exams) {
    if (exams == null) return;
    final parsed = parseExamCatalog(exams);
    if (parsed.isEmpty) return;
    _memory = parsed;
    version = version ?? 1;
  }

  void invalidateMemory() => _memory = null;

  Future<void> clearLocalCache() async {
    _memory = null;
    version = null;
    await _ui.clearLocalCache(UiConfigService.cacheKeyExamsCatalog);
    _ui.invalidateHandshake();
  }

  List<ExamGrade> gradesForStream(String? studyStream, {int? profileGrade}) {
    final base = _memory ?? const <ExamGrade>[];
    final filtered = filterExamCatalogByStream(base, studyStream);
    return sortExamGradesForProfile(filtered, profileGrade);
  }
}

final examsCatalogRepository = ExamsCatalogRepository();

// ── Parse helpers (TMA examCatalog.js) ───────────────────────────────────

bool isExamCatalogV2(Map<String, dynamic>? payload) {
  if (payload == null) return false;
  final grades = payload['grades'];
  if (grades is List && grades.isNotEmpty) return true;
  return payload['version'] == 2 && grades is List && grades.isNotEmpty;
}

int? parseGradeNumber(dynamic raw) {
  final m = RegExp(r'(\d{1,2})').firstMatch(raw?.toString() ?? '');
  return m == null ? null : int.tryParse(m.group(1)!);
}

String normalizeStudyStream(String? raw) {
  final s = (raw ?? '')
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[\s-]+'), '_');
  if (s == 'natural' || s == 'natural_science') return 'natural';
  if (s == 'social' || s == 'social_science') return 'social';
  return 'default';
}

String normalizeSubjectKey(String? raw) {
  return (raw ?? '')
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[\s-]+'), '_');
}

bool isStreamGrade(int? grade) => grade == 11 || grade == 12;

bool subjectMatchesStream(String? subjectKey, String? stream) {
  final normalized = normalizeStudyStream(stream);
  if (normalized == 'default') return true;
  final key = normalizeSubjectKey(subjectKey);
  final subjectStream = _subjectStream[key];
  if (subjectStream == null ||
      subjectStream == 'core' ||
      subjectStream == 'neutral') {
    return true;
  }
  return subjectStream == normalized;
}

String humanizeSlug(String? slug) {
  return (slug ?? '')
      .replaceAll(RegExp(r'\.json$', caseSensitive: false), '')
      .replaceAll(RegExp(r'^\d+[._-]*'), '')
      .replaceAll(RegExp(r'_model_exams?_\d+q$', caseSensitive: false), '')
      .replaceAll(RegExp(r'_model_exam(?:_set)?_\d+$', caseSensitive: false), '')
      .replaceAll('_', ' ')
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ')
      .trim();
}

String inferExamTypeFromFilename(String filename) {
  final base =
      filename.replaceAll(RegExp(r'\.json$', caseSensitive: false), '').toLowerCase();
  if (base.contains('matric_preparation') || base.contains('matric_preparation')) {
    return 'matric_preparation';
  }
  final m = RegExp(r'semester_(\d)_(midterm|final)').firstMatch(base);
  if (m != null) return 'semester_${m.group(1)}_${m.group(2)}';
  return '';
}

String formatExamTypeLabel(String examType) {
  if (_examTypeLabels.containsKey(examType)) return _examTypeLabels[examType]!;
  if (examType.isEmpty) return 'Exam Sets';
  return humanizeSlug(examType);
}

String _displayNameFromCatalogTitle(String title) {
  final t = title.trim();
  final sep = t.indexOf('·');
  if (sep != -1) return t.substring(sep + 1).trim();
  return t;
}

int? _yearEcForSet(int? setNum) {
  if (setNum == null) return null;
  return _startYearEc - (setNum - 1);
}

String formatExamBundleShortTitle(ExamBundleInfo bundle) {
  if (bundle.title.contains('·')) {
    return _displayNameFromCatalogTitle(bundle.title);
  }

  final examType = bundle.examType.isNotEmpty
      ? bundle.examType
      : inferExamTypeFromFilename(
          bundle.filename.isNotEmpty ? bundle.filename : bundle.id,
        );
  final nums = RegExp(r'set_(\d+)', caseSensitive: false).firstMatch(
    bundle.filename.isNotEmpty ? bundle.filename : bundle.id,
  );
  final setNum = nums == null ? null : int.tryParse(nums.group(1)!);
  final label = _examCardLabels[examType];
  final year = _yearEcForSet(setNum);
  if (label != null && year != null) return '$label - $year EC';
  if (bundle.title.isNotEmpty) return bundle.title;
  final slug = humanizeSlug(bundle.id);
  return slug.isNotEmpty ? slug : 'Exam';
}

List<ExamBundleGroup> groupBundlesByExamType(List<ExamBundleInfo> bundles) {
  final groups = <String, List<ExamBundleInfo>>{};
  for (final bundle in bundles) {
    final examType = bundle.examType.isNotEmpty
        ? bundle.examType
        : (inferExamTypeFromFilename(
                bundle.filename.isNotEmpty ? bundle.filename : bundle.id)
            .ifEmpty('other'));
    groups.putIfAbsent(examType, () => []).add(bundle);
  }
  final entries = groups.entries.toList()
    ..sort((a, b) {
      final ai = _examTypeOrder.indexOf(a.key);
      final bi = _examTypeOrder.indexOf(b.key);
      return (ai == -1 ? 99 : ai).compareTo(bi == -1 ? 99 : bi);
    });
  return [
    for (final e in entries)
      ExamBundleGroup(
        examType: e.key,
        label: formatExamTypeLabel(e.key),
        bundles: e.value,
      ),
  ];
}

ExamBundleInfo normalizeExamBundle(Map<String, dynamic> raw, String folder) {
  final filename = (raw['filename'] ?? raw['id'] ?? '').toString();
  final id = (raw['id'] ??
          filename.replaceAll(RegExp(r'\.json$', caseSensitive: false), ''))
      .toString();
  final examType = (raw['examType'] ?? raw['exam_type'] ?? '')
      .toString()
      .ifEmpty(inferExamTypeFromFilename(filename.isNotEmpty ? filename : id));
  final bundle = ExamBundleInfo(
    id: id,
    filename: filename.endsWith('.json') ? filename : '$filename.json',
    title: (raw['title'] ?? humanizeSlug(id).ifEmpty(id)).toString(),
    folder: folder,
    questionCount:
        int.tryParse('${raw['questionCount'] ?? raw['question_count'] ?? 0}') ??
            0,
    examType: examType,
  );
  return ExamBundleInfo(
    id: bundle.id,
    filename: bundle.filename,
    title: bundle.title,
    folder: bundle.folder,
    questionCount: bundle.questionCount,
    examType: bundle.examType,
    shortTitle: formatExamBundleShortTitle(bundle),
  );
}

ExamSubject normalizeExamSubject(Map<String, dynamic> raw) {
  final folder = (raw['folder'] ?? '').toString();
  final bundles = (raw['bundles'] as List? ?? const [])
      .whereType<Map>()
      .map((b) => normalizeExamBundle(Map<String, dynamic>.from(b), folder))
      .toList();
  return ExamSubject(
    key: (raw['key'] ?? raw['label'] ?? folder.split('/').last).toString(),
    label: (raw['label'] ?? raw['key'] ?? folder.split('/').last).toString(),
    folder: folder,
    bundles: bundles,
    bundleGroups: groupBundlesByExamType(bundles),
  );
}

ExamSubject normalizePastYearSubject(Map<String, dynamic> raw, String r2Prefix) {
  final filename =
      (raw['filename'] ?? '${(raw['key'] ?? 'subject').toString().toLowerCase()}.json')
          .toString();
  final id = (raw['key'] ??
          filename.replaceAll(RegExp(r'\.json$', caseSensitive: false), ''))
      .toString();
  final bundle = normalizeExamBundle({
    'id': id,
    'filename': filename,
    'title': raw['title'] ?? raw['label'] ?? id,
    'questionCount': raw['questionCount'] ?? raw['question_count'] ?? 0,
    'examType': 'past_year',
  }, r2Prefix);
  return ExamSubject(
    key: (raw['key'] ?? id).toString(),
    label: (raw['label'] ?? raw['key'] ?? id).toString(),
    folder: r2Prefix,
    bundles: [bundle],
    bundleGroups: [
      ExamBundleGroup(
        examType: 'past_year',
        label: 'Past Year Exam',
        bundles: [bundle],
      ),
    ],
  );
}

ExamPastYear normalizePastYear(Map<String, dynamic> raw) {
  final r2Prefix =
      (raw['r2Prefix'] ?? '${raw['key']}-${raw['stream'] ?? 'natural'}')
          .toString();
  final subjects = (raw['subjects'] as List? ?? const [])
      .whereType<Map>()
      .map((s) =>
          normalizePastYearSubject(Map<String, dynamic>.from(s), r2Prefix))
      .where((s) => s.bundles.isNotEmpty)
      .toList();
  return ExamPastYear(
    key: (raw['key'] ?? r2Prefix).toString(),
    label: (raw['label'] ?? raw['key'] ?? r2Prefix).toString(),
    stream: (raw['stream'] ?? 'natural').toString(),
    r2Prefix: r2Prefix,
    subjects: subjects,
  );
}

ExamSection normalizeExamSection(Map<String, dynamic> raw) {
  if (raw['layout'] == 'year_first') {
    final years = (raw['years'] as List? ?? const [])
        .whereType<Map>()
        .map((y) => normalizePastYear(Map<String, dynamic>.from(y)))
        .where((y) => y.subjects.isNotEmpty)
        .toList();
    return ExamSection(
      key: (raw['key'] ?? raw['label'] ?? 'section').toString(),
      label: (raw['label'] ?? raw['key'] ?? 'Exams').toString(),
      layout: 'year_first',
      years: years,
    );
  }
  final subjects = (raw['subjects'] as List? ?? const [])
      .whereType<Map>()
      .map((s) => normalizeExamSubject(Map<String, dynamic>.from(s)))
      .where((s) => s.bundles.isNotEmpty)
      .toList();
  return ExamSection(
    key: (raw['key'] ?? raw['label'] ?? 'section').toString(),
    label: (raw['label'] ?? raw['key'] ?? 'Exams').toString(),
    subjects: subjects,
  );
}

ExamGrade normalizeExamGrade(Map<String, dynamic> raw) {
  final sections = (raw['sections'] as List? ?? const [])
      .whereType<Map>()
      .map((s) => normalizeExamSection(Map<String, dynamic>.from(s)))
      .where((s) => s.isYearFirst
          ? s.years.isNotEmpty
          : s.subjects.isNotEmpty)
      .toList();
  final bundleCount = sections.fold<int>(0, (sum, section) {
    if (section.isYearFirst) {
      return sum +
          section.years.fold<int>(
            0,
            (ySum, year) =>
                ySum +
                year.subjects.fold<int>(
                  0,
                  (s2, subject) => s2 + subject.bundles.length,
                ),
          );
    }
    return sum +
        section.subjects.fold<int>(0, (s2, subject) => s2 + subject.bundles.length);
  });
  return ExamGrade(
    key: (raw['key'] ?? raw['label'] ?? 'Grade').toString(),
    label: (raw['label'] ?? raw['key'] ?? 'Grade').toString(),
    gradeNum: parseGradeNumber(raw['key'] ?? raw['label']),
    sections: sections,
    bundleCount: bundleCount,
  );
}

bool _isExamsStructure(Map<String, dynamic> payload) {
  if (payload.containsKey('categories') || payload.containsKey('grades')) {
    return false;
  }
  return payload.values.any(
    (v) => v is List && v.every((f) => f is String),
  );
}

int _questionCountFromFolder(String folder) {
  final m = RegExp(r'_(\d+)q$', caseSensitive: false).firstMatch(folder);
  return m == null ? 0 : int.tryParse(m.group(1)!) ?? 0;
}

List<ExamGrade> _flatExamsToCatalog(Map<String, dynamic> payload) {
  if (!_isExamsStructure(payload)) return const [];
  final gradeMap = <String, _FlatGrade>{};
  for (final entry in payload.entries) {
    final folder = entry.key;
    if (folder == 'version' || folder == 'grades' || folder == 'categories') {
      continue;
    }
    final files = entry.value;
    if (files is! List) continue;
    final parts = folder.split('/').where((p) => p.isNotEmpty).toList();
    final gradeKey = parts.isNotEmpty ? parts.first : folder;
    final grade = gradeMap.putIfAbsent(
      gradeKey,
      () => _FlatGrade(key: gradeKey, label: gradeKey),
    );
    var sectionKey = 'semester';
    var sectionLabel = 'Semester Exams';
    var subjectName = parts.length > 1 ? parts[1] : humanizeSlug(folder);
    if (parts.length >= 3) {
      sectionKey = parts[1];
      sectionLabel = humanizeSlug(parts[1]).ifEmpty(parts[1]);
      subjectName = parts[2];
    }
    final section = grade.sectionMap.putIfAbsent(
      sectionKey,
      () => _FlatSection(key: sectionKey, label: sectionLabel),
    );
    final bundles = files
        .whereType<String>()
        .map(
          (filename) => normalizeExamBundle(
            {
              'filename': filename,
              'questionCount': _questionCountFromFolder(folder),
            },
            folder,
          ),
        )
        .toList();
    section.subjects.add(
      normalizeExamSubject({
        'key': subjectName,
        'label': subjectName,
        'folder': folder,
        'bundles': bundles
            .map((b) => {
                  'id': b.id,
                  'filename': b.filename,
                  'title': b.title,
                  'questionCount': b.questionCount,
                  'examType': b.examType,
                })
            .toList(),
      }),
    );
  }
  return gradeMap.values
      .map(
        (g) => normalizeExamGrade({
          'key': g.key,
          'label': g.label,
          'sections': g.sectionMap.values
              .map(
                (s) => {
                  'key': s.key,
                  'label': s.label,
                  'subjects': s.subjects
                      .map(
                        (sub) => {
                          'key': sub.key,
                          'label': sub.label,
                          'folder': sub.folder,
                          'bundles': sub.bundles
                              .map(
                                (b) => {
                                  'id': b.id,
                                  'filename': b.filename,
                                  'title': b.title,
                                  'questionCount': b.questionCount,
                                  'examType': b.examType,
                                },
                              )
                              .toList(),
                        },
                      )
                      .toList(),
                },
              )
              .toList(),
        }),
      )
      .toList();
}

class _FlatGrade {
  _FlatGrade({required this.key, required this.label});
  final String key;
  final String label;
  final sectionMap = <String, _FlatSection>{};
}

class _FlatSection {
  _FlatSection({required this.key, required this.label});
  final String key;
  final String label;
  final subjects = <ExamSubject>[];
}

List<ExamGrade> parseExamCatalog(Map<String, dynamic>? payload) {
  if (payload == null) return const [];
  if (isExamCatalogV2(payload)) {
    return (payload['grades'] as List)
        .whereType<Map>()
        .map((g) => normalizeExamGrade(Map<String, dynamic>.from(g)))
        .where((g) => g.sections.isNotEmpty)
        .toList();
  }
  if (payload['categories'] is List) {
    final cats = (payload['categories'] as List).whereType<Map>();
    return [
      normalizeExamGrade({
        'key': 'legacy',
        'label': 'Model Exams',
        'sections': [
          {
            'key': 'all',
            'label': 'All Exams',
            'subjects': [
              for (final cat in cats)
                {
                  'key': cat['key'],
                  'label': cat['label'] ?? cat['key'],
                  'folder': cat['key'],
                  'bundles': [
                    for (final b in (cat['bundles'] as List? ?? const []))
                      if (b is Map)
                        {
                          ...Map<String, dynamic>.from(b),
                          'filename': b['filename'] ?? '${b['id']}.json',
                        },
                  ],
                },
            ],
          },
        ],
      }),
    ];
  }
  return _flatExamsToCatalog(payload);
}

/// G9–11: single semester section — skip section picker in UI.
List<ExamSection> examSectionsForGrade(ExamGrade? gradeNode) {
  final sections = gradeNode?.sections ?? const <ExamSection>[];
  if (sections.length == 1 && sections.first.key == 'semester') {
    return const [];
  }
  return sections;
}

bool _yearMatchesStream(ExamPastYear year, String stream) {
  final normalized = normalizeStudyStream(stream);
  if (normalized == 'default') return true;
  final yearStream = year.stream.toLowerCase();
  if (normalized == 'natural') return yearStream == 'natural';
  if (normalized == 'social') return yearStream == 'social';
  return true;
}

List<ExamGrade> filterExamCatalogByStream(
  List<ExamGrade> catalog,
  String? stream,
) {
  final normalized = normalizeStudyStream(stream);
  if (normalized == 'default') return catalog;
  return [
    for (final grade in catalog)
      if (!isStreamGrade(grade.gradeNum))
        grade
      else
      ExamGrade(
        key: grade.key,
        label: grade.label,
        gradeNum: grade.gradeNum,
        bundleCount: grade.bundleCount,
        sections: [
          for (final section in grade.sections)
            if (section.isYearFirst)
              ExamSection(
                key: section.key,
                label: section.label,
                layout: section.layout,
                years: [
                  for (final year in section.years)
                    if (_yearMatchesStream(year, normalized))
                      ExamPastYear(
                        key: year.key,
                        label: year.label,
                        stream: year.stream,
                        r2Prefix: year.r2Prefix,
                        subjects: [
                          for (final subject in year.subjects)
                            if (subjectMatchesStream(
                              subject.key,
                              normalized,
                            ))
                              subject,
                        ],
                      ),
                ].where((y) => y.subjects.isNotEmpty).toList(),
              )
            else
              ExamSection(
                key: section.key,
                label: section.label,
                subjects: [
                  for (final subject in section.subjects)
                    if (subjectMatchesStream(subject.key, normalized)) subject,
                ],
              ),
        ]
            .where((s) =>
                s.isYearFirst ? s.years.isNotEmpty : s.subjects.isNotEmpty)
            .toList(),
      ),
  ].where((g) => g.sections.isNotEmpty).toList();
}

/// Chip order is always grade 9 → 12. [profileGrade] only chooses which chip
/// starts selected; it does not jump to the front of the row.
List<ExamGrade> sortExamGradesForProfile(
  List<ExamGrade> catalog,
  int? profileGrade,
) {
  final list = [...catalog]..sort((a, b) {
      int order(ExamGrade g) =>
          g.gradeNum ??
          parseGradeNumber(g.label) ??
          parseGradeNumber(g.key) ??
          0;
      final byNumber = order(a).compareTo(order(b));
      if (byNumber != 0) return byNumber;
      return a.label.compareTo(b.label);
    });
  return list;
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
