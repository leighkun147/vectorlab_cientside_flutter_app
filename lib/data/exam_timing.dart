/// Model exam time limits — TMA `examTiming.js`.
library;

/// Minutes allowed per question, by normalized subject key.
const examMinutesPerQuestionMap = <String, double>{
  'mathematics': 3,
  'math': 3,
  'physics': 3,
  'chemistry': 2,
  'aptitude': 2,
  'economics': 2,
  'biology': 1.5,
  'history': 1.5,
  'geography': 1.5,
  'english': 1,
  'english_sat': 1,
};

const _defaultMinutesPerQuestion = 2.0;

String normalizeExamSubjectKey(String subject) {
  final key = subject.trim().toLowerCase();
  if (key.isEmpty) return '';
  if (key.contains('math')) return 'mathematics';
  if (key.contains('phys')) return 'physics';
  if (key.contains('chem')) return 'chemistry';
  if (key.contains('bio')) return 'biology';
  if (key.contains('econ')) return 'economics';
  if (key.contains('hist')) return 'history';
  if (key.contains('geo')) return 'geography';
  if (key.contains('eng') || key.contains('sat')) return 'english';
  if (key.contains('apt')) return 'aptitude';
  return key;
}

double examMinutesPerQuestion(String subject) {
  final key = normalizeExamSubjectKey(subject);
  final minutes = examMinutesPerQuestionMap[key];
  if (minutes != null && minutes > 0) return minutes;
  return _defaultMinutesPerQuestion;
}

/// Infer subject label from R2 folder path, e.g. `Grade 10/Biology`.
String subjectFromExamFolder(String folder) {
  final parts = folder.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  return parts.last;
}

int computeExamTimeLimitSeconds(String subject, int questionCount) {
  final count = questionCount < 0 ? 0 : questionCount;
  if (count == 0) return 0;
  final minutes = examMinutesPerQuestion(subject);
  return (count * minutes * 60).round();
}

/// Human label for UI, e.g. `90 min` or `1h 30m`.
String formatExamDuration(String subject, int questionCount) {
  final seconds = computeExamTimeLimitSeconds(subject, questionCount);
  if (seconds == 0) return '';
  final minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}
