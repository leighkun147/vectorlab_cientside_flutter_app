import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/study_models.dart';

/// Local chapters bootstrap (same payload shape as TMA `chapters.json`).
/// Later: load versioned config from CDN / VPS like `useChapters`.
class ChaptersRepository {
  Map<String, dynamic>? _raw;

  Future<void> load() async {
    if (_raw != null) return;
    final jsonStr = await rootBundle.loadString('assets/data/chapters.json');
    _raw = jsonDecode(jsonStr) as Map<String, dynamic>;
  }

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
      final units = entry.value as Map<String, dynamic>? ?? {};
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
    final units = data[fullKey] as Map<String, dynamic>?;
    if (units == null) return const [];

    return units.entries.map((e) {
      final topics = (e.value as List<dynamic>? ?? const [])
          .map((t) => t.toString())
          .toList();
      return ChapterUnit(title: e.key, topics: topics);
    }).toList();
  }
}
