import '../models/study_models.dart';

/// Flatten ordered learn path: hub parent pack (if any), then electrons.
/// Mirrors TMA `orderedLearnLabels`.
List<String> orderedLearnLabels(List<TopicNode> topics) {
  final out = <String>[];
  for (final t in topics) {
    if (t.isHub) {
      if (t.hasParentPack && t.label.isNotEmpty && !out.contains(t.label)) {
        out.add(t.label);
      }
      final kids = t.electrons.isNotEmpty
          ? t.electrons
          : t.children.where((c) => c != t.label);
      for (final c in kids) {
        if (c.isNotEmpty && !out.contains(c)) out.add(c);
      }
    } else if (t.label.isNotEmpty) {
      out.add(t.label);
    }
  }
  return out;
}

class ChapterProgress {
  const ChapterProgress({
    required this.completed,
    required this.current,
  });

  final Set<String> completed;
  final String? current;
}

/// Lightweight cursor: completed labels + first incomplete as current.
ChapterProgress resolveOrderedProgress({
  required List<String> orderedLabels,
  required Set<String> completedLabels,
}) {
  final completed = <String>{
    for (final l in orderedLabels)
      if (completedLabels.contains(l)) l,
  };
  String? current;
  for (final l in orderedLabels) {
    if (!completed.contains(l)) {
      current = l;
      break;
    }
  }
  return ChapterProgress(completed: completed, current: current);
}

/// Node visual state: completed | current | locked.
String resolveNodeState({
  required String topicLabel,
  required Set<String> completedSet,
  required String? currentTopic,
  required List<String> orderedLabels,
}) {
  if (completedSet.contains(topicLabel)) return 'completed';
  if (currentTopic == topicLabel) return 'current';
  if (currentTopic == null &&
      orderedLabels.isNotEmpty &&
      orderedLabels.first == topicLabel) {
    return 'current';
  }
  final curIdx = orderedLabels.indexOf(currentTopic ?? orderedLabels.first);
  final myIdx = orderedLabels.indexOf(topicLabel);
  if (myIdx >= 0 && curIdx >= 0 && myIdx > curIdx) return 'locked';
  if (myIdx >= 0 && curIdx < 0) return myIdx == 0 ? 'current' : 'locked';
  return 'locked';
}
