import '../data/subject_meta.dart';

/// Road map SVG asset paths — TMA `src/assets/roadmap`.
abstract final class RoadmapAssets {
  static const nodeCompleted = 'assets/roadmap/node_completed.svg';
  static const nodeCurrent = 'assets/roadmap/node_current.svg';
  static const nodeLocked = 'assets/roadmap/node_locked.svg';
  static const nodeMastery = 'assets/roadmap/node_mastery.svg';

  static const _bg = <String, String>{
    'biology': 'assets/roadmap/bg_biology.svg',
    'chemistry': 'assets/roadmap/bg_chemistry.svg',
    'physics': 'assets/roadmap/bg_physics.svg',
    'mathematics': 'assets/roadmap/bg_math.svg',
    'geography': 'assets/roadmap/bg_geography.svg',
    'history': 'assets/roadmap/bg_history.svg',
    'english': 'assets/roadmap/bg_english.svg',
    'english_sat': 'assets/roadmap/bg_english.svg',
    'aptitude': 'assets/roadmap/bg_aptitude.svg',
    'economics': 'assets/roadmap/bg_economics.svg',
  };

  static String backgroundFor(String subjectKey) {
    final key = subjectKey.toLowerCase().trim();
    return _bg[key] ?? 'assets/roadmap/bg_chemistry.svg';
  }

  static String nodeFor(String state) {
    switch (state) {
      case 'completed':
        return nodeCompleted;
      case 'current':
        return nodeCurrent;
      case 'mastery':
        return nodeMastery;
      default:
        return nodeLocked;
    }
  }

  static String subjectLabel(String key) => SubjectMetaCatalog.of(key).label;
}
