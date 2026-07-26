import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../../widgets/vl_podium.dart';
import 'olympiad_exam_view.dart';

/// Mirrors TMA `OlympiadHub` — active event card + historical board (API when authed).
class OlympiadHub extends ConsumerStatefulWidget {
  const OlympiadHub({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<OlympiadHub> createState() => _OlympiadHubState();
}

class _OlympiadHubState extends ConsumerState<OlympiadHub> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _active;
  Map<String, dynamic>? _leaderboard;
  bool _inExam = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final app = ref.read(appControllerProvider);
    if (!app.isAuthenticated) {
      setState(() {
        _loading = false;
        _active = null;
        _leaderboard = {
          'title': 'Last National Olympiad',
          'entries': [
            {'rank': 1, 'uid': 'Kidus', 'score': 94, 'name': 'Kidus'},
            {'rank': 2, 'uid': 'Marta', 'score': 91, 'name': 'Marta'},
            {'rank': 3, 'uid': 'Abel', 'score': 88, 'name': 'Abel'},
          ],
        };
      });
      return;
    }

    try {
      final api = ref.read(apiClientProvider);
      final active = await api.get('/api/olympiads/active');
      Map<String, dynamic>? board;
      try {
        board = await api.get('/api/olympiads/leaderboard');
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _active = active;
        _leaderboard = board;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_inExam && _active != null) {
      final oly = _active!['olympiad'] is Map
          ? Map<String, dynamic>.from(_active!['olympiad'] as Map)
          : Map<String, dynamic>.from(_active!);
      final id = oly['id']?.toString() ?? '';
      final title = (oly['title'] ?? oly['name'] ?? 'Olympiad').toString();
      final bundle = (oly['vercel_bundle_name'] ??
              oly['bundle_name'] ??
              oly['r2_folder'] ??
              id)
          .toString();
      final mins = int.tryParse('${oly['duration_minutes'] ?? 60}') ?? 60;
      return OlympiadExamView(
        olympiadId: id,
        title: title,
        bundleName: bundle,
        durationMinutes: mins,
        onExit: () {
          setState(() => _inExam = false);
          _load();
        },
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        GestureDetector(
          onTap: widget.onBack,
          child: const Row(
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentGreen),
              SizedBox(width: 8),
              Text(
                'Back to Community Hub',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentGreen,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Olympiads',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Scheduled national competitions with live leaderboards',
          style: TextStyle(fontSize: 12, color: VlColors.hint),
        ),
        const SizedBox(height: 16),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: CircularProgressIndicator(color: VlColors.accentOrange),
            ),
          )
        else if (_error != null)
          Text(_error!, style: const TextStyle(color: VlColors.accentRed))
        else ...[
          _ActiveCard(
            active: _active,
            onOpen: () {
              final app = ref.read(appControllerProvider);
              if (!app.isAuthenticated) {
                app.showToast(
                  'Sign in to enter a live olympiad',
                  type: ToastType.info,
                );
                return;
              }
              setState(() => _inExam = true);
            },
          ),
          const SizedBox(height: 16),
          _HistoricalBoard(leaderboard: _leaderboard),
        ],
      ],
    );
  }
}

class _ActiveCard extends ConsumerWidget {
  const _ActiveCard({this.active, required this.onOpen});

  final Map<String, dynamic>? active;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final oly = active?['olympiad'] is Map
        ? Map<String, dynamic>.from(active!['olympiad'] as Map)
        : active;
    final title = (oly?['title'] ?? 'No live olympiad').toString();
    final status = (oly?['status'] ?? 'idle').toString();
    final hasLive = oly != null && oly['id'] != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: VlColors.accentOrange.withValues(alpha: 0.25),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VlColors.accentOrange.withValues(alpha: 0.15),
            VlColors.accentPurple.withValues(alpha: 0.1),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.military_tech, color: VlColors.accentOrange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: VlColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            hasLive
                ? 'Status: $status'
                : 'Past winners appear below. Check back when the next event opens.',
            style: const TextStyle(fontSize: 12, color: VlColors.hint),
          ),
          if (hasLive) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onOpen,
                style: FilledButton.styleFrom(
                  backgroundColor: VlColors.accentOrange,
                  foregroundColor: Colors.black,
                ),
                child: const Text('Open olympiad'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoricalBoard extends StatelessWidget {
  const _HistoricalBoard({this.leaderboard});

  final Map<String, dynamic>? leaderboard;

  @override
  Widget build(BuildContext context) {
    final entriesRaw = leaderboard?['entries'];
    final entries = <LeaderboardEntry>[];
    if (entriesRaw is List) {
      for (final e in entriesRaw.whereType<Map>()) {
        final m = Map<String, dynamic>.from(e);
        entries.add(
          LeaderboardEntry(
            rank: int.tryParse('${m['rank'] ?? 0}') ?? 0,
            name: (m['name'] ?? m['uid'] ?? 'Student').toString(),
            xp: 0,
            score: int.tryParse('${m['score'] ?? 0}'),
            uid: m['uid']?.toString(),
          ),
        );
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'HISTORICAL NATIONAL LEADERBOARD',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: VlColors.accentOrange,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            (leaderboard?['title'] ?? 'Past winners').toString(),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: VlColors.text,
            ),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Past winners will appear here after the next Olympiad concludes.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: VlColors.hint),
              ),
            )
          else ...[
            if (entries.length >= 3) VlPodium(topThree: entries.take(3).toList()),
            const SizedBox(height: 12),
            for (final e in entries.take(20))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: e.rank <= 3
                              ? VlColors.accentOrange.withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: 0.1),
                        ),
                        child: Text(
                          '${e.rank}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: e.rank <= 3
                                ? VlColors.accentOrange
                                : VlColors.hint,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          e.name,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: VlColors.text,
                          ),
                        ),
                      ),
                      Text(
                        '${e.score ?? 0}%',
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
        ],
      ),
    );
  }
}
