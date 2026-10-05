// In-memory question bank counts from the boot row.
// Challenge / H2H available labels — 0 D1 while configuring.
// Mirrors TMA `src/lib/questionBankCounts.js`.

bool isChapterOnlyMatchSubject(String? raw) {
  final s = (raw ?? '').toLowerCase().trim();
  return s.contains('english') ||
      s.contains('aptitude') ||
      s.contains('logic') ||
      s == 'english_sat' ||
      s == 'reading_comprehension';
}

String normalizeBankSubject(String? raw) {
  final subj = (raw ?? '').toLowerCase().trim();
  if (subj.contains('bio')) return 'biology';
  if (subj.contains('chem')) return 'chemistry';
  if (subj.contains('phys')) return 'physics';
  if (subj.contains('math')) return 'mathematics';
  if (subj.contains('econ')) return 'economics';
  if (subj.contains('hist')) return 'history';
  if (subj.contains('geo')) return 'geography';
  if (subj.contains('aptitude') || subj.contains('logic')) return 'aptitude';
  if (subj.contains('eng') || subj.contains('sat')) return 'english';
  return subj;
}

Map<String, dynamic>? _asStringKeyedMap(dynamic raw) {
  if (raw is! Map) return null;
  return {
    for (final e in raw.entries) e.key.toString(): e.value,
  };
}

Map<String, dynamic>? _findChapterMap(
  Map<String, dynamic> subjectMap,
  String chapter,
) {
  if (subjectMap.containsKey(chapter)) {
    return _asStringKeyedMap(subjectMap[chapter]);
  }
  final needle = chapter.toLowerCase().trim();
  for (final e in subjectMap.entries) {
    final k = e.key.toLowerCase();
    if (k == needle || k.contains(needle) || needle.contains(k)) {
      return _asStringKeyedMap(e.value);
    }
  }
  return null;
}

int _findSubCount(Map<String, dynamic>? subMap, String? subChapter) {
  if (subMap == null) return 0;
  if (subChapter == null || subChapter.trim().isEmpty) {
    return subMap.values.fold<int>(0, (sum, n) {
      if (n is Map) {
        // Nested hub → leaf map: sum leaves.
        return sum +
            n.values.fold<int>(
              0,
              (s2, v) => s2 + (int.tryParse('$v') ?? 0),
            );
      }
      return sum + (int.tryParse('$n') ?? 0);
    });
  }
  if (subMap.containsKey(subChapter)) {
    final v = subMap[subChapter];
    if (v is Map) {
      return v.values.fold<int>(0, (s, n) => s + (int.tryParse('$n') ?? 0));
    }
    return int.tryParse('$v') ?? 0;
  }
  final needle = subChapter.toLowerCase().trim();
  for (final e in subMap.entries) {
    final k = e.key.toLowerCase();
    if (k == needle || k.contains(needle) || needle.contains(k)) {
      final v = e.value;
      if (v is Map) {
        return v.values.fold<int>(0, (s, n) => s + (int.tryParse('$n') ?? 0));
      }
      return int.tryParse('$v') ?? 0;
    }
  }
  return 0;
}

/// Count questions available for challenge / H2H filters from boot bank JSON.
int countAvailableFromBank({
  required Map<String, dynamic>? bank,
  required Object? grade,
  required String? subject,
  required String? chapter,
  String? subChapter,
}) {
  final grades = _asStringKeyedMap(bank?['grades']);
  if (grades == null) return 0;

  final gradeKey = '${grade ?? ''}'.trim();
  final subjectKey = normalizeBankSubject(subject);
  final chapterName = (chapter ?? '').trim();
  final sub = isChapterOnlyMatchSubject(subject)
      ? ''
      : (subChapter ?? '').trim();

  if (gradeKey.isEmpty || subjectKey.isEmpty || chapterName.isEmpty) return 0;

  final gradeMap = _asStringKeyedMap(grades[gradeKey]) ??
      _asStringKeyedMap(grades['${int.tryParse(gradeKey) ?? gradeKey}']);
  if (gradeMap == null) return 0;

  final subjectMap = _asStringKeyedMap(gradeMap[subjectKey]) ??
      _asStringKeyedMap(gradeMap[(subject ?? '').toLowerCase()]);
  if (subjectMap == null) return 0;

  final subMap = _findChapterMap(subjectMap, chapterName);
  return _findSubCount(subMap, sub.isEmpty ? null : sub);
}
