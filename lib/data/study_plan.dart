import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'chapters_repository.dart';
import '../models/study_models.dart';

/// Weekly study plan — same lookup, timetable, and cursor rules as the Mini App
/// (`studyPlan.js` + `studyPlanProgress.js`). Week index comes from boot
/// `curriculum.effective_week_index`, which the Worker advances every Monday
/// in Africa/Addis_Ababa.
const studyPlanCachePrefix = 'vl_study_plan_v6';

const studyPlanDayKeys = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
];

const _updatedAtMin = 1000000000000;

String normalizeStudyStream(String? raw) {
  final s = (raw ?? '').toLowerCase().trim();
  if (s == 'natural' || s == 'natural_science') return 'natural';
  if (s == 'social' || s == 'social_science') return 'social';
  return 'default';
}

String resolvePlanPeriod(String? adminPeriod, int grade) {
  if (adminPeriod == 'off_season') return 'off_season';
  if (grade == 12 &&
      (adminPeriod == 'semester_1' || adminPeriod == 'semester_2')) {
    return 'matric_prep';
  }
  return adminPeriod ?? 'off_season';
}

String streamKeyForPlan(int grade, String? studyStream) {
  final stream = normalizeStudyStream(studyStream);
  if (grade == 11 || grade == 12) {
    if (stream == 'natural') return 'natural_science';
    if (stream == 'social') return 'social_science';
    return 'natural_science';
  }
  return 'common';
}

String resolvePlanSlotKey(int grade, String? studyStream, String? adminPeriod) {
  final g = grade.clamp(9, 12);
  return 'grade_${g}_${streamKeyForPlan(g, studyStream)}_${resolvePlanPeriod(adminPeriod, g)}';
}

String periodLabel(String? period) {
  switch (period) {
    case 'off_season':
      return 'Summer Study (Yekremt Tnat)';
    case 'semester_1':
      return 'Semester 1';
    case 'semester_2':
      return 'Semester 2';
    case 'matric_prep':
      return 'Matric prep';
    default:
      return period ?? '';
  }
}

String eatWeekdayKey([DateTime? now]) {
  final utc = (now ?? DateTime.now()).toUtc();
  final eat = utc.add(const Duration(hours: 3));
  return studyPlanDayKeys[eat.weekday - 1];
}

String eatDayLabel(String dayKey) {
  switch (dayKey) {
    case 'tuesday':
      return 'Tuesday';
    case 'wednesday':
      return 'Wednesday';
    case 'thursday':
      return 'Thursday';
    case 'friday':
      return 'Friday';
    case 'saturday':
      return 'Saturday';
    case 'sunday':
      return 'Sunday';
    default:
      return 'Monday';
  }
}

int? parseGradeNumber(dynamic raw) {
  final m = RegExp(r'(\d{1,2})').firstMatch('${raw ?? ''}');
  if (m == null) return null;
  return int.tryParse(m.group(1)!);
}

class StudyPlanLookup {
  const StudyPlanLookup({
    required this.grade,
    required this.stream,
    required this.period,
    required this.planPeriod,
    required this.slotKey,
    required this.weekIndex,
  });

  final int grade;
  final String stream;
  final String period;
  final String planPeriod;
  final String slotKey;
  final int weekIndex;

  static StudyPlanLookup? resolve({
    required int? grade,
    required String? studyStream,
    required Map<String, dynamic>? curriculum,
  }) {
    if (grade == null || curriculum == null) return null;
    final g = grade.clamp(9, 12);
    final adminPeriod = (curriculum['period'] ?? 'off_season').toString();
    final week = int.tryParse('${curriculum['effective_week_index'] ?? 0}') ?? 0;
    return StudyPlanLookup(
      grade: g,
      stream: normalizeStudyStream(studyStream),
      period: adminPeriod,
      planPeriod: resolvePlanPeriod(adminPeriod, g),
      slotKey: resolvePlanSlotKey(g, studyStream, adminPeriod),
      weekIndex: week < 0 ? 0 : week,
    );
  }
}

class StudyPlanTopic {
  const StudyPlanTopic({
    required this.subjectLabel,
    this.chapter,
    this.subchapter,
    this.unit,
    this.title,
    this.type = 'new',
    this.isExam = false,
    this.grade,
    this.pathIndex = -1,
    this.dayKey,
    this.session = 1,
    this.filename,
    this.id,
  });

  final String subjectLabel;
  final String? chapter;
  final String? subchapter;
  final String? unit;
  final String? title;
  final String type;
  final bool isExam;
  final int? grade;
  final int pathIndex;
  final String? dayKey;
  final int session;
  final String? filename;
  final String? id;

  String get displayTitle {
    final text = (subchapter ?? chapter ?? title ?? filename ?? '').trim();
    return text.isEmpty ? 'Topic' : text;
  }

  StudyPlanTopic copyWith({int? pathIndex, String? dayKey, int? session}) {
    return StudyPlanTopic(
      subjectLabel: subjectLabel,
      chapter: chapter,
      subchapter: subchapter,
      unit: unit,
      title: title,
      type: type,
      isExam: isExam,
      grade: grade,
      pathIndex: pathIndex ?? this.pathIndex,
      dayKey: dayKey ?? this.dayKey,
      session: session ?? this.session,
      filename: filename,
      id: id,
    );
  }
}

class StudyPlanSession {
  const StudyPlanSession({
    required this.session,
    required this.olympiad,
    required this.topics,
    this.label,
  });

  final int session;
  final bool olympiad;
  final String? label;
  final List<StudyPlanTopic> topics;
}

class StudyPlanDay {
  const StudyPlanDay({required this.dayKey, required this.sessions});

  final String dayKey;
  final List<StudyPlanSession> sessions;
}

class StudyPlanProgress {
  const StudyPlanProgress({
    required this.slotKey,
    required this.weekIndex,
    required this.index,
    required this.updatedAt,
  });

  final String slotKey;
  final int weekIndex;
  final int index;
  final int updatedAt;

  Map<String, dynamic> toJson() => {
        'slotKey': slotKey,
        'weekIndex': weekIndex,
        'index': index,
        'updatedAt': updatedAt,
      };

  static StudyPlanProgress? tryParse(dynamic raw) {
    if (raw == null) return null;
    dynamic obj = raw;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed == 'null') return null;
      try {
        obj = jsonDecode(trimmed);
      } catch (_) {
        return null;
      }
    }
    if (obj is! Map) return null;
    final slotKey = '${obj['slotKey'] ?? ''}'.trim();
    if (slotKey.isEmpty) return null;
    var updatedAt = int.tryParse('${obj['updatedAt'] ?? 0}') ?? 0;
    if (updatedAt > 0 && updatedAt < _updatedAtMin) updatedAt = 0;
    return StudyPlanProgress(
      slotKey: slotKey,
      weekIndex: _nonNeg(obj['weekIndex']),
      index: _nonNeg(obj['index']),
      updatedAt: updatedAt < 0 ? 0 : updatedAt,
    );
  }
}

int _nonNeg(dynamic raw) {
  final n = int.tryParse('$raw') ?? 0;
  return n < 0 ? 0 : n;
}

/// Same slot/week keeps the higher index. A different week keeps the newer stamp.
StudyPlanProgress? pickStudyPlanProgress(
  StudyPlanProgress? cloud,
  StudyPlanProgress? disk,
) {
  if (cloud == null) return disk;
  if (disk == null) return cloud;
  if (cloud.slotKey == disk.slotKey && cloud.weekIndex == disk.weekIndex) {
    if (cloud.index != disk.index) {
      return cloud.index > disk.index ? cloud : disk;
    }
    if (cloud.updatedAt != disk.updatedAt) {
      return cloud.updatedAt >= disk.updatedAt ? cloud : disk;
    }
    return cloud;
  }
  if (cloud.updatedAt != 0 || disk.updatedAt != 0) {
    return cloud.updatedAt >= disk.updatedAt ? cloud : disk;
  }
  if (cloud.index != disk.index) {
    return cloud.index > disk.index ? cloud : disk;
  }
  return cloud;
}

String _norm(dynamic value) {
  return '${value ?? ''}'.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

bool _subjectKeysMatch(dynamic a, dynamic b) {
  final ka = ChaptersRepository.normalizeSubjectKey('${a ?? ''}');
  final kb = ChaptersRepository.normalizeSubjectKey('${b ?? ''}');
  if (ka.isNotEmpty && kb.isNotEmpty && ka == kb) return true;
  return _norm(a) == _norm(b);
}

Map<String, dynamic>? _asMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return null;
}

List<dynamic> _asList(dynamic raw) => raw is List ? raw : const [];

StudyPlanTopic? _topicFromPlanEntry(
  Map<String, dynamic> topic,
  String subjectLabel,
  String type,
) {
  return StudyPlanTopic(
    subjectLabel: subjectLabel,
    chapter: topic['chapter']?.toString(),
    subchapter: topic['subchapter']?.toString(),
    unit: topic['unit']?.toString() ?? topic['chapter']?.toString(),
    title: topic['title']?.toString(),
    type: type,
    grade: parseGradeNumber(topic['grade']),
    filename: topic['filename']?.toString(),
    id: topic['id']?.toString(),
  );
}

List<StudyPlanTopic> flattenWeekTopics(Map<String, dynamic>? week) {
  final subjects = _asMap(week?['subjects']);
  if (subjects == null) return const [];
  final examWeek = week?['is_exam_week'] == true;
  final out = <StudyPlanTopic>[];
  for (final entry in subjects.entries) {
    final block = _asMap(entry.value);
    if (block == null) continue;
    for (final topic in [
      ..._asList(block['new_topics']),
      ..._asList(block['g12_coursework_topics']),
    ]) {
      final map = _asMap(topic);
      if (map == null) continue;
      final parsed = _topicFromPlanEntry(map, entry.key, 'new');
      if (parsed != null) out.add(parsed);
    }
    for (final topic in _asList(block['g9_11_revision_topics'])) {
      final map = _asMap(topic);
      if (map == null) continue;
      final parsed = _topicFromPlanEntry(map, entry.key, 'revision');
      if (parsed != null) out.add(parsed);
    }
    for (final topic in _asList(block['review_topics'])) {
      final map = _asMap(topic);
      if (map == null) continue;
      final parsed = _topicFromPlanEntry(map, entry.key, 'review');
      if (parsed != null) out.add(parsed);
    }
    if (examWeek) {
      for (final exam in _asList(block['assigned_model_exams'])) {
        final map = _asMap(exam);
        if (map == null) continue;
        out.add(
          StudyPlanTopic(
            subjectLabel: entry.key,
            title: (map['title'] ?? map['filename'])?.toString(),
            filename: map['filename']?.toString(),
            id: map['id']?.toString(),
            isExam: true,
            type: 'exam',
          ),
        );
      }
    }
  }
  return out;
}

StudyPlanTopic? resolveDailyCellTopic(
  Map<String, dynamic> cell,
  Map<String, dynamic>? week,
) {
  final label = _norm(cell['label'] ?? cell['subchapter'] ?? cell['chapter']);
  final kind = cell['kind'] == 'review' || cell['kind'] == 'revision'
      ? cell['kind'].toString()
      : 'new';
  final pool = flattenWeekTopics(week)
      .where((t) => !t.isExam && _subjectKeysMatch(t.subjectLabel, cell['subject']))
      .toList();
  StudyPlanTopic? match;
  for (final t in pool) {
    if (_norm(t.subchapter) == label) {
      match = t;
      break;
    }
  }
  if (match == null) {
    for (final t in pool) {
      if (_norm(t.chapter) == label) {
        match = t;
        break;
      }
    }
  }
  if (match == null) {
    for (final t in pool) {
      final sub = _norm(t.subchapter ?? t.chapter);
      if (sub.isNotEmpty &&
          label.isNotEmpty &&
          (sub.contains(label) || label.contains(sub))) {
        match = t;
        break;
      }
    }
  }
  if (match != null) {
    return StudyPlanTopic(
      subjectLabel: match.subjectLabel,
      chapter: match.chapter,
      subchapter: match.subchapter,
      unit: match.unit,
      title: match.title,
      type: kind,
      grade: match.grade,
      filename: match.filename,
      id: cell['id']?.toString() ?? match.id,
    );
  }
  final meta = _asMap(week?['plan_metadata']);
  final text = (cell['label'] ?? cell['subchapter'] ?? cell['chapter'])?.toString();
  return StudyPlanTopic(
    subjectLabel: (cell['subject'] ?? cell['subjectLabel'] ?? '').toString(),
    unit: text,
    chapter: text,
    subchapter: (cell['label'] ?? cell['subchapter'] ?? cell['chapter'])?.toString(),
    type: kind,
    grade: parseGradeNumber(meta?['grade']),
    id: cell['id']?.toString(),
  );
}

List<StudyPlanTopic>? flattenDailyScheduleTopics(Map<String, dynamic>? week) {
  final schedule = _asMap(week?['daily_schedule']);
  if (schedule == null) return null;
  final out = <StudyPlanTopic>[];
  for (final dayKey in studyPlanDayKeys) {
    for (final raw in _asList(schedule[dayKey])) {
      final session = _asMap(raw);
      if (session == null || session['olympiad'] == true) continue;
      for (final cell in _asList(session['topics'])) {
        final map = _asMap(cell);
        if (map == null) continue;
        final resolved = resolveDailyCellTopic(map, week);
        if (resolved == null) continue;
        out.add(
          resolved.copyWith(
            pathIndex: out.length,
            dayKey: dayKey,
            session: int.tryParse('${session['session']}') ?? 1,
          ),
        );
      }
    }
  }
  return out;
}

List<StudyPlanTopic> flattenPlanTopics(Map<String, dynamic>? week) {
  final daily = flattenDailyScheduleTopics(week);
  if (daily != null && daily.isNotEmpty) return daily;
  final flat = flattenWeekTopics(week);
  return [
    for (var i = 0; i < flat.length; i++) flat[i].copyWith(pathIndex: i),
  ];
}

bool weekHasDailySchedule(Map<String, dynamic>? week) {
  return _asMap(week?['daily_schedule']) != null;
}

List<StudyPlanDay> buildWeekTimetable(
  Map<String, dynamic>? week, [
  List<StudyPlanTopic>? foxTopics,
]) {
  final schedule = _asMap(week?['daily_schedule']);
  if (schedule == null) return const [];
  final fox = foxTopics ?? flattenDailyScheduleTopics(week) ?? const [];
  final used = <int>{};

  int pathIndexFor(StudyPlanTopic resolved) {
    if (resolved.isExam) return -1;
    bool close(StudyPlanTopic t, bool fuzzy) {
      if (!_subjectKeysMatch(t.subjectLabel, resolved.subjectLabel)) return false;
      final a = _norm(t.subchapter ?? t.chapter);
      final b = _norm(resolved.subchapter ?? resolved.chapter);
      if (!fuzzy) return a == b;
      return a.isNotEmpty && b.isNotEmpty && (a.contains(b) || b.contains(a));
    }

    int claim(bool fuzzy) {
      for (var i = 0; i < fox.length; i++) {
        if (used.contains(i)) continue;
        if (close(fox[i], fuzzy)) {
          used.add(i);
          return i;
        }
      }
      return -1;
    }

    final exact = claim(false);
    if (exact >= 0) return exact;
    return claim(true);
  }

  return [
    for (final dayKey in studyPlanDayKeys)
      StudyPlanDay(
        dayKey: dayKey,
        sessions: [
          for (final raw in _asList(schedule[dayKey]))
            if (_asMap(raw) != null)
              () {
                final session = _asMap(raw)!;
                if (session['olympiad'] == true) {
                  return StudyPlanSession(
                    session: int.tryParse('${session['session']}') ?? 3,
                    olympiad: true,
                    label: session['label']?.toString() ?? 'Olympiad',
                    topics: const [],
                  );
                }
                final topics = <StudyPlanTopic>[];
                for (final cell in _asList(session['topics'])) {
                  final map = _asMap(cell);
                  if (map == null) continue;
                  final resolved = resolveDailyCellTopic(map, week);
                  if (resolved == null) continue;
                  topics.add(
                    resolved.copyWith(
                      dayKey: dayKey,
                      session: int.tryParse('${session['session']}') ?? 1,
                      pathIndex: pathIndexFor(resolved),
                    ),
                  );
                }
                return StudyPlanSession(
                  session: int.tryParse('${session['session']}') ?? 1,
                  olympiad: false,
                  label: session['label']?.toString(),
                  topics: topics,
                );
              }(),
        ],
      ),
  ];
}

Map<String, dynamic>? currentWeek(
  Map<String, dynamic>? plan,
  int weekIndex,
) {
  final schedule = plan?['weekly_schedule'];
  if (schedule is! List || schedule.isEmpty) return null;
  final idx = weekIndex.clamp(0, schedule.length - 1);
  return _asMap(schedule[idx]);
}

String topicIdentity(StudyPlanTopic topic) {
  if (topic.isExam) {
    return 'exam::${topic.subjectLabel}::${topic.id ?? topic.filename ?? topic.title ?? ''}';
  }
  final grade = '${topic.grade ?? ''}'.replaceAll(RegExp(r'\D'), '');
  final subject = topic.subjectLabel.trim().toLowerCase();
  final unit = (topic.unit ?? topic.chapter ?? '').trim().toLowerCase();
  final sub = (topic.subchapter ?? topic.chapter ?? '').trim().toLowerCase();
  return '$grade::$subject::$unit::$sub';
}

bool studySessionMatchesTopic({
  required int? grade,
  required String? subjectKey,
  required String? subjectLabel,
  required String? chapter,
  required String? topic,
  required StudyPlanTopic planTopic,
}) {
  if (planTopic.isExam) return false;
  final sessionId = topicIdentity(
    StudyPlanTopic(
      subjectLabel: subjectLabel ?? subjectKey ?? '',
      grade: grade,
      unit: chapter,
      chapter: chapter,
      subchapter: topic,
    ),
  );
  if (sessionId == topicIdentity(planTopic)) return true;
  final subA = (topic ?? '').trim().toLowerCase();
  final subB = (planTopic.subchapter ?? planTopic.chapter ?? '').trim().toLowerCase();
  if (subA.isEmpty || subB.isEmpty) return false;
  final subClose = subA == subB || subA.contains(subB) || subB.contains(subA);
  final keyA = ChaptersRepository.normalizeSubjectKey(subjectKey ?? subjectLabel ?? '');
  final keyB = ChaptersRepository.normalizeSubjectKey(planTopic.subjectLabel);
  if (subClose && keyA.isNotEmpty && keyA == keyB) return true;
  return subClose && subA.length >= 8;
}

ChapterUnit? findStudyChapterForTopic(
  List<ChapterUnit> chapters,
  String? chapterName,
  String? topicLabel,
) {
  final chapterWant = (chapterName ?? '').trim();
  final topicWant = (topicLabel ?? '').trim();
  if (chapterWant.isNotEmpty) {
    for (final c in chapters) {
      if (c.name == chapterWant) return c;
    }
    final lower = chapterWant.toLowerCase();
    for (final c in chapters) {
      if (c.name.toLowerCase() == lower) return c;
    }
  }
  if (topicWant.isEmpty) return null;
  for (final ch in chapters) {
    if (ch.topics.contains(topicWant)) return ch;
    for (final node in ch.topicNodes) {
      if (node.label.trim() == topicWant) return ch;
      if (node.children.contains(topicWant) || node.electrons.contains(topicWant)) {
        return ch;
      }
    }
  }
  return null;
}

abstract final class StudyPlanCache {
  static String keyFor(String slotKey) => '${studyPlanCachePrefix}_$slotKey';

  static Future<Map<String, dynamic>?> read(String slotKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(slotKey));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  static Future<void> write(String slotKey, Map<String, dynamic> payload) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyFor(slotKey), jsonEncode(payload));
  }
}
