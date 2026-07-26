class SubjectInfo {
  const SubjectInfo({
    required this.key,
    required this.fullKey,
    required this.chapterCount,
    required this.subchapterCount,
  });

  final String key;
  final String fullKey;
  final int chapterCount;
  final int subchapterCount;
}

class ChapterUnit {
  const ChapterUnit({
    required this.title,
    required this.topics,
  });

  final String title;
  final List<String> topics;
}

class ToastMessage {
  const ToastMessage({
    required this.id,
    required this.message,
    this.type = ToastType.success,
  });

  final int id;
  final String message;
  final ToastType type;
}

enum ToastType { success, error, info }

enum StudyViewMode { subjects, chapters }
