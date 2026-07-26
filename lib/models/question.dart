/// Canonical question dict — mirrors TMA `questionShape.js` / `toQuestionDict`.
class VlQuestion {
  const VlQuestion({
    required this.id,
    required this.question,
    required this.options,
    required this.correctAnswerIndex,
    this.explanation = '',
    this.subject = 'general',
    this.grade,
    this.chapter = '',
    this.subChapter = '',
    this.difficultyLevel,
    this.blockId = '0',
  });

  final String id;
  final String question;
  final List<String> options;
  final int correctAnswerIndex;
  final String explanation;
  final String subject;
  final int? grade;
  final String chapter;
  final String subChapter;
  final String? difficultyLevel;
  final String blockId;

  String get topic =>
      subChapter.isNotEmpty ? subChapter : (chapter.isNotEmpty ? chapter : 'General');

  String get questionId => id;

  int get correctIndex => correctAnswerIndex;

  factory VlQuestion.fromJson(
    Map<String, dynamic> raw, {
    String subjectKey = 'general',
    int? gradeHint,
  }) {
    final chapter = (raw['chapter'] ?? '').toString();
    final subChapter = (raw['sub_chapter'] ?? '').toString();
    final gradeVal = raw['Grade'] ?? raw['grade'] ?? gradeHint;
    final grade = gradeVal == null || gradeVal == ''
        ? null
        : int.tryParse(gradeVal.toString());
    final correct = raw['correct_answer_index'] ?? raw['correctIndex'] ?? 0;
    final subject = (raw['subject'] ?? subjectKey).toString();
    final text = (raw['question'] ?? '').toString();
    final id = (raw['id'] ?? raw['question_id'] ?? '').toString().isNotEmpty
        ? (raw['id'] ?? raw['question_id']).toString()
        : '${subjectKey}_${raw['block_id'] ?? '0'}_${_hashQuestion(text)}';

    final opts = raw['options'];
    return VlQuestion(
      id: id,
      question: text,
      options: opts is List ? opts.map((e) => e.toString()).toList() : const [],
      correctAnswerIndex: correct is int ? correct : int.tryParse('$correct') ?? 0,
      explanation: (raw['explanation'] ?? '').toString(),
      subject: subject,
      grade: grade,
      chapter: chapter,
      subChapter: subChapter,
      difficultyLevel: raw['difficulty_level']?.toString(),
      blockId: (raw['block_id'] ?? '0').toString(),
    );
  }

  static String _hashQuestion(String text) {
    var h = 0;
    for (final unit in text.codeUnits) {
      h = ((h << 5) - h + unit) & 0x7fffffff;
    }
    return h.toRadixString(36);
  }
}

class SessionAnswerEntry {
  const SessionAnswerEntry({
    required this.questionId,
    required this.topic,
    required this.subject,
    required this.selectedIndex,
    required this.correctIndex,
    required this.isCorrect,
    required this.timeSpentSeconds,
    required this.timestamp,
    this.timedOut = false,
  });

  final String questionId;
  final String topic;
  final String subject;
  final int selectedIndex;
  final int correctIndex;
  final bool isCorrect;
  final double timeSpentSeconds;
  final DateTime timestamp;
  final bool timedOut;

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        'topic': topic,
        'subject': subject,
        'selectedIndex': selectedIndex,
        'correctIndex': correctIndex,
        'isCorrect': isCorrect,
        'timeSpentSeconds': timeSpentSeconds,
        'timedOut': timedOut,
        'timestamp': timestamp.toIso8601String(),
      };
}

enum QuizType { sprint, battle, vault }

const optionLetters = ['A', 'B', 'C', 'D', 'E', 'F'];
