import 'dart:math' as math;

import '../models/study_models.dart';

class RoadLayoutNode {
  const RoadLayoutNode({
    required this.id,
    required this.index,
    required this.kind,
    required this.label,
    required this.x,
    required this.y,
    this.electrons = const [],
    this.hasParentPack = true,
    this.topic,
  });

  final String id;
  final int index;

  /// leaf | hub | mastery
  final String kind;
  final String label;
  final double x;
  final double y;
  final List<String> electrons;
  final bool hasParentPack;
  final TopicNode? topic;
}

class RoadLayout {
  const RoadLayout({
    required this.nodes,
    required this.pathD,
    required this.height,
    required this.width,
  });

  final List<RoadLayoutNode> nodes;
  final String pathD;
  final double height;
  final double width;
}

const double _nodeGapY = 130;
const double _startY = 72;
const double _centerX = 180;
const double _zigOffset = 70;

/// Zigzag layout for chapter road map nodes — TMA `buildRoadLayout`.
RoadLayout buildRoadLayout(List<TopicNode> topics) {
  const width = 360.0;
  final nodes = <RoadLayoutNode>[];
  var y = _startY;

  for (var i = 0; i < topics.length; i++) {
    final topic = topics[i];
    final side = i.isEven ? -1.0 : 1.0;
    final x = _centerX + side * _zigOffset;
    nodes.add(
      RoadLayoutNode(
        id: 'topic-$i',
        index: i,
        kind: topic.isHub ? 'hub' : 'leaf',
        label: topic.label,
        electrons: topic.electrons,
        hasParentPack: topic.hasParentPack,
        x: x,
        y: y,
        topic: topic,
      ),
    );
    y += _nodeGapY;
  }

  if (nodes.isNotEmpty) {
    nodes.add(
      RoadLayoutNode(
        id: 'mastery',
        index: nodes.length,
        kind: 'mastery',
        label: 'Chapter complete',
        x: _centerX,
        y: y,
      ),
    );
    y += 100;
  }

  final pathNodes = nodes
      .where((n) => n.kind != 'mastery' || nodes.length > 1)
      .toList();
  final path = StringBuffer();
  for (var i = 0; i < pathNodes.length; i++) {
    final n = pathNodes[i];
    if (i == 0) {
      path.write('M ${n.x} ${n.y}');
    } else {
      final prev = pathNodes[i - 1];
      final midY = (prev.y + n.y) / 2;
      path.write(
        ' C ${prev.x} $midY, ${n.x} $midY, ${n.x} ${n.y}',
      );
    }
  }

  return RoadLayout(
    nodes: nodes,
    pathD: path.toString(),
    height: y + 40 < 320 ? 320 : y + 40,
    width: width,
  );
}

({double x, double y}) polarToXY(int index, int total, double radius) {
  final angle =
      (-math.pi / 2) + (index / (total < 1 ? 1 : total)) * math.pi * 2;
  return (
    x: math.cos(angle) * radius,
    y: math.sin(angle) * radius,
  );
}
