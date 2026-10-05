/// Deterministic academic R2 keys — TMA `academicKeys.js`.
/// Orchestrator does one R2 GET of this key (1 Class B).
library;

import '../../models/study_models.dart';

String gradeFolder(int grade) => 'Grade $grade';

String subjectFolder(String? subjectKey, [String? subjectLabel]) {
  final label = subjectLabel?.trim();
  if (label != null && label.isNotEmpty) return label;
  const map = {
    'biology': 'Biology',
    'chemistry': 'Chemistry',
    'physics': 'Physics',
    'mathematics': 'Mathematics',
    'geography': 'Geography',
    'history': 'History',
    'economics': 'Economics',
    'english': 'English',
    'english_sat': 'English',
    'reading_comprehension': 'Reading Comprehension',
    'aptitude': 'Aptitude',
  };
  final key = (subjectKey ?? '').toLowerCase();
  return map[key] ?? (subjectKey ?? 'general');
}

bool isChapterOnlyMatchSubject(String? raw) {
  final key = (raw ?? '').toLowerCase();
  return key == 'english' ||
      key == 'english_sat' ||
      key == 'aptitude' ||
      key.contains('eng') ||
      key.contains('aptitude');
}

bool isReadingComprehensionSubject(String? raw) {
  final key = (raw ?? '').toLowerCase();
  return key == 'reading_comprehension' ||
      (key.contains('reading') && key.contains('comprehension'));
}

/// Where a topic JSON lives under a unit (TMA `packPathMeta`).
({bool nested, String? hubFolder}) packPathMeta(
  List<TopicNode>? topics,
  String topicLabel,
) {
  final want = topicLabel.trim();
  if (want.isEmpty || topics == null) {
    return (nested: false, hubFolder: null);
  }
  for (final t in topics) {
    if (!t.isHub) continue;
    if (t.label.trim() == want) {
      return (nested: t.hasParentPack, hubFolder: null);
    }
    final kids = [...t.electrons, ...t.children];
    if (kids.any((c) => c.trim() == want && c.trim() != t.label.trim())) {
      return (nested: false, hubFolder: t.label);
    }
  }
  return (nested: false, hubFolder: null);
}

String academicObjectFileName(String topic) {
  final base = topic.trim().replaceAll(RegExp(r'\.+$'), '');
  return '$base.json';
}

String buildAcademicKey({
  required String kind,
  required int grade,
  required String subjectKey,
  String? subjectLabel,
  required String unit,
  required String topic,
  String? hubFolder,
  bool nested = false,
  List<TopicNode>? topics,
}) {
  final g = gradeFolder(grade);
  final s = subjectFolder(subjectKey, subjectLabel);
  final file = academicObjectFileName(topic);
  var nest = nested;
  var hub = hubFolder;
  if (topics != null && (hub == null || hub.isEmpty) && !nest) {
    final meta = packPathMeta(topics, topic);
    nest = meta.nested;
    hub = meta.hubFolder;
  }

  final rcUnderEnglish = isChapterOnlyMatchSubject(subjectKey) &&
      RegExp(r'reading comprehension', caseSensitive: false).hasMatch(unit);
  if (isReadingComprehensionSubject(subjectKey) || rcUnderEnglish) {
    return '$kind/$g/English/Reading Comprehension/$file';
  }
  if (isChapterOnlyMatchSubject(subjectKey)) {
    return '$kind/$g/$s/$file';
  }
  if (hub != null &&
      hub.trim().isNotEmpty &&
      hub.trim() != topic.trim()) {
    return '$kind/$g/$s/$unit/$hub/$file';
  }
  if (nest) {
    return '$kind/$g/$s/$unit/$topic/$file';
  }
  return '$kind/$g/$s/$unit/$file';
}

String buildMcqKey({
  required int grade,
  required String subjectKey,
  String? subjectLabel,
  required String unit,
  required String topic,
  String? hubFolder,
  bool nested = false,
  List<TopicNode>? topics,
}) =>
    buildAcademicKey(
      kind: 'mcq',
      grade: grade,
      subjectKey: subjectKey,
      subjectLabel: subjectLabel,
      unit: unit,
      topic: topic,
      hubFolder: hubFolder,
      nested: nested,
      topics: topics,
    );

String buildLearnKey({
  required int grade,
  required String subjectKey,
  String? subjectLabel,
  required String unit,
  required String topic,
  String? hubFolder,
  bool nested = false,
  List<TopicNode>? topics,
}) =>
    buildAcademicKey(
      kind: 'learning_cards',
      grade: grade,
      subjectKey: subjectKey,
      subjectLabel: subjectLabel,
      unit: unit,
      topic: topic,
      hubFolder: hubFolder,
      nested: nested,
      topics: topics,
    );

String buildExamKey({required String folder, required String filename}) {
  final file =
      filename.endsWith('.json') ? filename : '$filename.json';
  return 'model_exams/$folder/$file';
}
