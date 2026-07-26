import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../../widgets/vl_podium.dart';

/// Mirrors TMA `LeaderboardTab.jsx` — live `/api/leaderboard`, cache, podium + sticky self.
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
  String? _error;
  bool _bootstrapped = false;

  static const _cacheKey = 'vl_leaderboard_overall_v2';

  @override
  void initState() {
    super.initState();
    Future.microtask(_bootstrap);
  }

  Future<void> _bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    // Drop legacy demo cache so fake names never resurface.
    await prefs.remove('vl_leaderboard_cache_v1');

    final raw = prefs.getString(_cacheKey);
    var hadCache = false;
    if (raw != null) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final list = (data['entries'] as List? ?? [])
            .whereType<Map>()
            .map((e) => LeaderboardEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (list.isNotEmpty && mounted) {
          hadCache = true;
          setState(() {
            _entries = list;
            _userRank = int.tryParse('${data['userRank']}');
            _cachedAt = DateTime.tryParse('${data['cachedAt']}');
            _loading = false;
          });
        }
      } catch (_) {}
    }

    _bootstrapped = true;
    // TMA: cache hit → show local only; miss → fetch once.
    if (!hadCache) {
      await _load(silent: true);
    } else {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _load({bool silent = false}) async {
    final app = ref.read(appControllerProvider);

    if (!app.isAuthenticated) {
      if (!mounted) return;
      setState(() {
        _entries = [];
        _userRank = null;
        _cachedAt = null;
        _loading = false;
        _error = app.demoMode
            ? 'Sign in with Telegram to see live national rankings.'
            : 'Sign in to see live national rankings.';
      });
      return;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final api = ref.read(apiClientProvider);
      final data = await api.fetchLeaderboard(grade: 'overall', limit: 50);
      final list = (data['entries'] as List? ?? [])
          .whereType<Map>()
          .map((e) => LeaderboardEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final rank = int.tryParse('${data['userRank'] ?? data['my_rank']}');
      await _persist(list, userRank: rank);

      if (!silent) {
        try {
          final profileData = await api.fetchProfile();
          final profile = profileData['profile'];
          if (profile is Map) {
            app.applyProfileFromApi(Map<String, dynamic>.from(profile));
          }
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _entries = list;
        _userRank = rank;
        _cachedAt = DateTime.now();
        _loading = false;
        _error = null;
      });
      if (!silent) app.showToast('Rankings updated');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_entries.isEmpty) _error = e.message;
      });
      if (!silent) {
        app.showToast(e.message, type: ToastType.error);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_entries.isEmpty) {
          _error = 'Could not load rankings. Pull refresh to retry.';
        }
      });
      if (!silent) {
        app.showToast('Rankings refresh failed', type: ToastType.error);
      }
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

  String? get _cachedLabel {
    final t = _cachedAt;
    if (t == null) return null;
    const months = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = t.hour.toString().padLeft(2, '0');
    final min = t.minute.toString().padLeft(2, '0');
    return '${months[t.month]} ${t.day} · $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final profile = app.userProfile;
    final displayName = profile.name.isEmpty ? 'You' : profile.name;
    final authed = app.isAuthenticated;

    // When user signs in / out, refresh the board (after first bootstrap).
    ref.listen<AppController>(appControllerProvider, (prev, next) {
      if (!_bootstrapped) return;
      final was = prev?.isAuthenticated ?? false;
      final now = next.isAuthenticated;
      if (was != now) {
        Future.microtask(() => _load(silent: true));
      }
    });

    final topThree = _entries.take(3).toList();
    final rest =
        _entries.length > 3 ? _entries.sublist(3) : <LeaderboardEntry>[];

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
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
                          Icon(
                            Icons.emoji_events,
                            color: Color(0xFFFACC15),
                            size: 20,
                          ),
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
                        !authed
                            ? 'Live board requires Telegram sign-in'
                            : _cachedLabel != null
                                ? 'Cached · $_cachedLabel · Tap refresh for live'
                                : (_loading
                                    ? 'Loading rankings…'
                                    : 'Tap refresh for live rankings'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: VlColors.hint,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: (!authed || _loading)
                      ? null
                      : () => _load(silent: false),
                  icon: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: VlColors.hint,
                          ),
                        )
                      : const Icon(Icons.refresh, color: VlColors.hint),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (!authed)
              _SignInPrompt(demoMode: app.demoMode)
            else if (_loading && _entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Text(
                    'Loading rankings…',
                    style: TextStyle(color: VlColors.hint),
                  ),
                ),
              )
            else if (_error != null && _entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: VlColors.hint),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => _load(silent: false),
                      child: const Text('Retry'),
                    ),
                  ],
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
                _RankRow(entry: user),
            ],
          ],
        ),
        if (authed)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Material(
              color: VlColors.accentBlue.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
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
          ),
      ],
    );
  }
}

class _SignInPrompt extends StatelessWidget {
  const _SignInPrompt({required this.demoMode});

  final bool demoMode;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 8),
      child: Column(
        children: [
          Icon(
            Icons.emoji_events_outlined,
            size: 40,
            color: VlColors.hint.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 14),
          Text(
            demoMode
                ? 'Demo mode has no live rankings'
                : 'Sign in to see national rankings',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: VlColors.text,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'XP ranks come from the same Cloudflare / Upstash board as the Telegram Mini App — no dummy names.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.4, color: VlColors.hint),
          ),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.entry});

  final LeaderboardEntry entry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '${entry.rank}',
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
              entry.name.isNotEmpty ? entry.name[0].toUpperCase() : '?',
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
                  entry.name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: VlColors.text,
                  ),
                ),
                if (entry.grade != null)
                  Text(
                    'Grade ${entry.grade}',
                    style: const TextStyle(fontSize: 10, color: VlColors.hint),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${entry.xp}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: VlColors.accentGreen,
                ),
              ),
              Text(
                '🔥 ${entry.streak}d',
                style: const TextStyle(
                  fontSize: 10,
                  color: VlColors.accentOrange,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
