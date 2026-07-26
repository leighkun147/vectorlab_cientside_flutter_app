import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../../widgets/vl_podium.dart';

/// Mirrors TMA `LeaderboardTab.jsx` — podium + list + sticky self row + cache.
class LeaderboardTab extends ConsumerStatefulWidget {
  const LeaderboardTab({super.key});

  @override
  ConsumerState<LeaderboardTab> createState() => _LeaderboardTabState();
}

class _LeaderboardTabState extends ConsumerState<LeaderboardTab> {
  List<LeaderboardEntry> _entries = [];
  int? _userRank;
  DateTime? _cachedAt;
  bool _loading = true;

  static const _cacheKey = 'vl_leaderboard_cache_v1';

  @override
  void initState() {
    super.initState();
    Future.microtask(_bootstrap);
  }

  Future<void> _bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw != null) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final list = (data['entries'] as List? ?? [])
            .whereType<Map>()
            .map((e) => LeaderboardEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (mounted) {
          setState(() {
            _entries = list;
            _userRank = int.tryParse('${data['userRank']}');
            _cachedAt = DateTime.tryParse('${data['cachedAt']}');
            _loading = list.isEmpty;
          });
        }
        if (list.isNotEmpty) return;
      } catch (_) {}
    }
    await _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    setState(() => _loading = true);
    final app = ref.read(appControllerProvider);

    if (!app.isAuthenticated) {
      final demo = _demoEntries(app.userProfile.name, app.userProfile.xp);
      await _persist(demo, userRank: 4);
      if (!mounted) return;
      setState(() {
        _entries = demo;
        _userRank = 4;
        _cachedAt = DateTime.now();
        _loading = false;
      });
      if (!silent) {
        app.showToast('Demo rankings (sign in for live board)');
      }
      return;
    }

    try {
      final api = ref.read(apiClientProvider);
      final data = await api.fetchLeaderboard();
      final list = (data['entries'] as List? ?? [])
          .whereType<Map>()
          .map((e) => LeaderboardEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final rank = int.tryParse('${data['userRank']}');
      await _persist(list, userRank: rank);
      if (!mounted) return;
      setState(() {
        _entries = list;
        _userRank = rank;
        _cachedAt = DateTime.now();
        _loading = false;
      });
      if (!silent) app.showToast('Rankings updated');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      if (!silent) {
        ref.read(appControllerProvider).showToast(
              e.message,
              type: ToastType.error,
            );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _persist(List<LeaderboardEntry> list, {int? userRank}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cacheKey,
      jsonEncode({
        'entries': [
          for (final e in list)
            {
              'rank': e.rank,
              'name': e.name,
              'xp': e.xp,
              'uid': e.uid,
              'grade': e.grade,
              'streak': e.streak,
              'avatar': e.avatar,
            },
        ],
        'userRank': userRank,
        'cachedAt': DateTime.now().toIso8601String(),
      }),
    );
  }

  List<LeaderboardEntry> _demoEntries(String name, int xp) {
    return [
      const LeaderboardEntry(rank: 1, name: 'Kidus', xp: 12400, streak: 12, grade: 12),
      const LeaderboardEntry(rank: 2, name: 'Hanna', xp: 11850, streak: 9, grade: 11),
      const LeaderboardEntry(rank: 3, name: 'Yonas', xp: 10920, streak: 7, grade: 12),
      LeaderboardEntry(
        rank: 4,
        name: name.isEmpty ? 'You' : name,
        xp: xp < 100 ? 2400 : xp,
        streak: 3,
        grade: 12,
      ),
      const LeaderboardEntry(rank: 5, name: 'Marta', xp: 2100, streak: 4, grade: 10),
      const LeaderboardEntry(rank: 6, name: 'Abel', xp: 1880, streak: 2, grade: 9),
    ];
  }

  String? get _cachedLabel {
    final t = _cachedAt;
    if (t == null) return null;
    final m = t.month;
    final d = t.day;
    final h = t.hour.toString().padLeft(2, '0');
    final min = t.minute.toString().padLeft(2, '0');
    const months = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[m]} $d · $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(appControllerProvider).userProfile;
    final displayName = profile.name.isEmpty ? 'You' : profile.name;
    final topThree = _entries.take(3).toList();
    final rest = _entries.length > 3 ? _entries.sublist(3) : <LeaderboardEntry>[];

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.emoji_events,
                              color: Color(0xFFFACC15), size: 20),
                          SizedBox(width: 8),
                          Text(
                            'National Rankings',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: VlColors.text,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _cachedLabel != null
                            ? 'Cached · $_cachedLabel · Tap refresh for live'
                            : (_loading
                                ? 'Loading rankings…'
                                : 'Tap refresh for live rankings'),
                        style: const TextStyle(fontSize: 12, color: VlColors.hint),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _loading ? null : () => _load(silent: false),
                  icon: AnimatedRotation(
                    turns: _loading ? 1 : 0,
                    duration: const Duration(milliseconds: 800),
                    child: const Icon(Icons.refresh, color: VlColors.hint),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading && _entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Text('Loading rankings…',
                      style: TextStyle(color: VlColors.hint)),
                ),
              )
            else if (_entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Text(
                  'No rankings yet. Complete a sprint to appear on the board!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: VlColors.hint),
                ),
              )
            else ...[
              if (topThree.isNotEmpty) VlPodium(topThree: topThree),
              const SizedBox(height: 16),
              for (final user in rest)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: VlColors.card,
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: Colors.white.withValues(alpha: 0.05)),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '${user.rank}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: VlColors.hint,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        child: Text(
                          user.name.isNotEmpty
                              ? user.name[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: VlColors.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.name,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: VlColors.text,
                              ),
                            ),
                            if (user.grade != null)
                              Text(
                                'Grade ${user.grade}',
                                style: const TextStyle(
                                    fontSize: 10, color: VlColors.hint),
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${user.xp}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: VlColors.accentGreen,
                            ),
                          ),
                          Text(
                            '🔥 ${user.streak}d',
                            style: const TextStyle(
                              fontSize: 10,
                              color: VlColors.accentOrange,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 88,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: VlColors.accentBlue.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: VlColors.accentBlue.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Text(
                  _userRank != null ? '#$_userRank' : '—',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: VlColors.accentBlue,
                  ),
                ),
                const SizedBox(width: 10),
                CircleAvatar(
                  radius: 16,
                  backgroundColor: VlColors.card,
                  child: Text(
                    displayName[0].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: VlColors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    displayName,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: VlColors.text,
                    ),
                  ),
                ),
                Text(
                  '${profile.xp} XP',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: VlColors.accentGreen,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
