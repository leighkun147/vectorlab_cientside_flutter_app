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

/// Nested topic for chapter road map (TMA `nestedTopicsFromUnit`).
class TopicNode {
  const TopicNode({
    required this.label,
    this.children = const [],
    this.electrons = const [],
    this.isHub = false,
    this.hasParentPack = true,
  });

  final String label;
  final List<String> children;
  final List<String> electrons;
  final bool isHub;
  final bool hasParentPack;
}

class ChapterUnit {
  const ChapterUnit({
    required this.title,
    required this.topics,
    this.topicNodes = const [],
  });

  final String title;

  /// Flat topic labels (practice filter / counts).
  final List<String> topics;

  /// Nested road-map nodes (hubs + leaves).
  final List<TopicNode> topicNodes;

  String get name => title;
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

enum StudyViewMode { subjects, chapters, roadmap }

/// Sheet selection from a road-map node tap.
class SheetTopic {
  const SheetTopic({
    required this.chapter,
    required this.topic,
    this.state = 'current',
    this.kind = 'leaf',
    this.hubFolder,
    this.nested = false,
  });

  final String chapter;
  final String topic;
  final String state;
  final String kind;
  final String? hubFolder;
  final bool nested;
}

/// Normalized learning card (TMA `learnCdn.normalizeCard`).
class LearnCard {
  const LearnCard({
    required this.id,
    required this.type,
    required this.payload,
  });

  final String id;
  final String type;
  final Map<String, dynamic> payload;
}

class LearnSession {
  const LearnSession({
    required this.cards,
    required this.topic,
    required this.chapter,
    required this.grade,
    required this.subjectKey,
    required this.subjectLabel,
    this.chapterTopics = const [],
    this.hubFolder,
    this.nested = false,
    this.fromPlan = false,
  });

  final List<LearnCard> cards;
  final String topic;
  final String chapter;
  final int grade;
  final String subjectKey;
  final String subjectLabel;
  final List<TopicNode> chapterTopics;
  final String? hubFolder;
  final bool nested;

  /// Opened from this week's study plan. Completing it advances the week cursor.
  final bool fromPlan;
}
