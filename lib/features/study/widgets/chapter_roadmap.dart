import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../data/roadmap_assets.dart';
import '../../../data/roadmap_layout.dart';
import '../../../data/topic_progress.dart';
import '../../../models/study_models.dart';
import 'electron_shell_node.dart';
import 'roadmap_node.dart';

/// Mirrors TMA `ChapterRoadMap.jsx`.
class ChapterRoadMap extends StatelessWidget {
  const ChapterRoadMap({
    super.key,
    required this.chapter,
    required this.subjectKey,
    required this.completedLabels,
    required this.onSelectTopic,
  });

  final ChapterUnit chapter;
  final String subjectKey;
  final Set<String> completedLabels;
  final void Function(SheetTopic topic) onSelectTopic;

  @override
  Widget build(BuildContext context) {
    final topics = chapter.topicNodes.isNotEmpty
        ? chapter.topicNodes
        : chapter.topics
            .map(
              (l) => TopicNode(
                label: l,
                isHub: false,
                hasParentPack: true,
              ),
            )
            .toList();
    final ordered = orderedLearnLabels(topics);
    final progress = resolveOrderedProgress(
      orderedLabels: ordered,
      completedLabels: completedLabels,
    );
    final layout = buildRoadLayout(topics);
    final bg = RoadmapAssets.backgroundFor(subjectKey);
    final allDone =
        ordered.isNotEmpty && ordered.every(progress.completed.contains);

    String nodeState(String label) => resolveNodeState(
          topicLabel: label,
          completedSet: progress.completed,
          currentTopic: progress.current,
          orderedLabels: ordered,
        );

    return Container(
      constraints: const BoxConstraints(minHeight: 420),
      decoration: BoxDecoration(
        color: const Color(0xFF05070F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: SvgPicture.asset(bg, fit: BoxFit.cover),
          ),
          Positioned.fill(
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.2)),
          ),
          SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
            child: SizedBox(
              width: layout.width,
              height: layout.height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RoadPathPainter(layout.nodes),
                    ),
                  ),
                  for (final node in layout.nodes)
                    if (node.kind == 'mastery')
                      Positioned(
                        left: node.x - 48,
                        top: node.y - 48,
                        child: Column(
                          children: [
                            Opacity(
                              opacity: allDone ? 1 : 0.35,
                              child: ColorFiltered(
                                colorFilter: allDone
                                    ? const ColorFilter.mode(
                                        Colors.transparent,
                                        BlendMode.dst,
                                      )
                                    : const ColorFilter.matrix(<double>[
                                        0.2126, 0.7152, 0.0722, 0, 0,
                                        0.2126, 0.7152, 0.0722, 0, 0,
                                        0.2126, 0.7152, 0.0722, 0, 0,
                                        0, 0, 0, 1, 0,
                                      ]),
                                child: SvgPicture.asset(
                                  RoadmapAssets.nodeMastery,
                                  width: allDone ? 96 : 72,
                                  height: allDone ? 96 : 72,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Mastery',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: Colors.amber.shade200.withValues(
                                  alpha: 0.9,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (node.kind == 'hub')
                      Positioned(
                        left: node.x - 80,
                        top: node.y - 95,
                        child: ElectronShellNode(
                          label: node.label,
                          parentState: nodeState(node.label),
                          parentClickable: node.hasParentPack,
                          electrons: [
                            for (final e in node.electrons)
                              (label: e, state: nodeState(e)),
                          ],
                          onParentClick: () {
                            if (!node.hasParentPack) return;
                            onSelectTopic(
                              SheetTopic(
                                chapter: chapter.title,
                                topic: node.label,
                                kind: 'parent',
                                nested: true,
                                state: nodeState(node.label),
                              ),
                            );
                          },
                          onElectronClick: (label, state) {
                            onSelectTopic(
                              SheetTopic(
                                chapter: chapter.title,
                                topic: label,
                                kind: 'electron',
                                hubFolder: node.label,
                                state: state,
                              ),
                            );
                          },
                        ),
                      )
                    else
                      Positioned(
                        left: node.x - 48,
                        top: node.y - 48,
                        child: RoadmapNodeWidget(
                          state: nodeState(node.label),
                          label: node.label,
                          onTap: () {
                            onSelectTopic(
                              SheetTopic(
                                chapter: chapter.title,
                                topic: node.label,
                                kind: 'leaf',
                                state: nodeState(node.label),
                              ),
                            );
                          },
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoadPathPainter extends CustomPainter {
  _RoadPathPainter(this.nodes);
  final List<RoadLayoutNode> nodes;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = nodes.where((n) => n.kind != 'mastery' || nodes.length > 1).toList();
    if (pts.length < 2) return;
    final path = Path()..moveTo(pts.first.x, pts.first.y);
    for (var i = 1; i < pts.length; i++) {
      final prev = pts[i - 1];
      final n = pts[i];
      final midY = (prev.y + n.y) / 2;
      path.cubicTo(prev.x, midY, n.x, midY, n.x, n.y);
    }
    final paint = Paint()
      ..color = const Color(0xFF00F0FF).withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _RoadPathPainter oldDelegate) =>
      oldDelegate.nodes != nodes;
}
