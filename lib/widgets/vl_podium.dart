import 'package:flutter/material.dart';

import '../../core/theme/vl_colors.dart';

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.name,
    required this.xp,
    this.uid,
    this.grade,
    this.streak = 0,
    this.avatar,
    this.score,
  });

  final int rank;
  final String name;
  final int xp;
  final String? uid;
  final int? grade;
  final int streak;
  final String? avatar;
  /// Challenge/olympiad score % when used as standings.
  final int? score;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      rank: int.tryParse('${json['rank'] ?? 0}') ?? 0,
      name: (json['name'] ?? json['uid'] ?? 'Student').toString(),
      xp: int.tryParse('${json['xp'] ?? 0}') ?? 0,
      uid: json['uid']?.toString(),
      grade: int.tryParse('${json['grade'] ?? ''}'),
      streak: int.tryParse('${json['streak'] ?? 0}') ?? 0,
      avatar: json['avatar']?.toString(),
      score: int.tryParse('${json['score'] ?? ''}'),
    );
  }
}

/// TMA-style 2nd · 1st · 3rd podium.
class VlPodium extends StatelessWidget {
  const VlPodium({super.key, required this.topThree});

  final List<LeaderboardEntry> topThree;

  @override
  Widget build(BuildContext context) {
    final ordered = [
      topThree.length > 1 ? topThree[1] : null,
      topThree.isNotEmpty ? topThree[0] : null,
      topThree.length > 2 ? topThree[2] : null,
    ];

    const configs = [
      _Pedestal(rank: 2, height: 80, label: '🥈', ring: Color(0x80C0C0C0)),
      _Pedestal(rank: 1, height: 112, label: '🥇', ring: Color(0x80FACC15)),
      _Pedestal(rank: 3, height: 64, label: '🥉', ring: Color(0x80FB923C)),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(
            child: ordered[i] == null
                ? const SizedBox.shrink()
                : _PodiumColumn(entry: ordered[i]!, config: configs[i]),
          ),
      ],
    );
  }
}

class _Pedestal {
  const _Pedestal({
    required this.rank,
    required this.height,
    required this.label,
    required this.ring,
  });
  final int rank;
  final double height;
  final String label;
  final Color ring;
}

class _PodiumColumn extends StatelessWidget {
  const _PodiumColumn({required this.entry, required this.config});

  final LeaderboardEntry entry;
  final _Pedestal config;

  @override
  Widget build(BuildContext context) {
    final accent = config.rank == 1
        ? const Color(0xFFFACC15)
        : config.rank == 2
            ? const Color(0xFFC0C0C0)
            : const Color(0xFFFB923C);

    return Column(
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [accent, accent.withValues(alpha: 0.7)],
            ),
            border: Border.all(color: config.ring, width: 2),
          ),
          child: Text(
            (entry.avatar != null && entry.avatar!.isNotEmpty)
                ? entry.avatar!
                : (entry.name.isNotEmpty ? entry.name[0].toUpperCase() : '?'),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: Colors.black,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          entry.score != null
              ? '${entry.score}%'
              : '${entry.xp} XP',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: VlColors.accentGreen,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: config.height,
          width: double.infinity,
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            border: Border.all(color: accent.withValues(alpha: 0.2)),
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                accent.withValues(alpha: 0.2),
                accent.withValues(alpha: 0.05),
              ],
            ),
          ),
          child: Text(config.label, style: const TextStyle(fontSize: 22)),
        ),
      ],
    );
  }
}
