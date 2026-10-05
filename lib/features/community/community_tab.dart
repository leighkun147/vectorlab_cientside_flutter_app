import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../core/time/ethiopian_time.dart';
import '../../data/api_client.dart';
import '../../data/academic/academic_pack_client.dart';
import '../../data/question_pack_service.dart';
import '../../data/telegram_share.dart';
import '../../data/subject_meta.dart';
import '../../models/app_tab.dart';
import '../../models/question.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../study/widgets/roadmap_node.dart'; // For BouncingPressable
import 'challenge_schedule_fields.dart';
import 'head_to_head_hub.dart';
import 'olympiad_hub.dart';

enum _HubSection { menu, challenges, olympiads }

enum _ChallengeView { main, create, lobby }

/// Mirrors TMA `CommunityTab.jsx` hub structure.
class CommunityTab extends ConsumerStatefulWidget {
  const CommunityTab({super.key});

  @override
  ConsumerState<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends ConsumerState<CommunityTab> {
  _HubSection _section = _HubSection.menu;
  _ChallengeView _view = _ChallengeView.main;
  final _joinCtrl = TextEditingController();
  String? _generatedCode;
  /// Create/join response kept in memory for battle pack (TMA activeChallenge).
  Map<String, dynamic>? _activeChallenge;
  DateTime? _scheduledStart;
  int? _createGrade;
  String? _createSubject;
  String? _createChapter;
  bool _bankRefreshArmed = false;
  String? _createSubChapter;
  int _startMinutes = defaultStartMinutes;
  int _durationMin = defaultDurationMinutes;
  int _questionCount = 10;
  bool _creating = false;
  bool _sharingInvite = false;
  int? _availableCount;
  bool _countingAvailable = false;
  static const _minQ = 5;
  static const _maxQ = 40;

  @override
  void initState() {
    super.initState();
    ref.read(appControllerProvider).pushBackHandler(_onAndroidBack);
  }

  @override
  void dispose() {
    ref.read(appControllerProvider).removeBackHandler(_onAndroidBack);
    _joinCtrl.dispose();
    super.dispose();
  }

  bool _onAndroidBack() {
    final app = ref.read(appControllerProvider);
    if (app.activeTab != AppTab.community) return false;
    if (_section == _HubSection.olympiads) {
      setState(() => _section = _HubSection.menu);
      return true;
    }
    if (_section == _HubSection.challenges) {
      if (_view == _ChallengeView.lobby || _view == _ChallengeView.create) {
        setState(() {
          _view = _ChallengeView.main;
          _generatedCode = null;
          _activeChallenge = null;
        });
        return true;
      }
      setState(() {
        _section = _HubSection.menu;
        _view = _ChallengeView.main;
        _generatedCode = null;
        _activeChallenge = null;
      });
      return true;
    }
    return false;
  }

  int get _maxSelectable {
    final available = _availableCount;
    if (available == null) return _maxQ;
    return available.clamp(_minQ, _maxQ);
  }

  Future<void> _refreshAvailableCount() async {
    final app = ref.read(appControllerProvider);
    final subject = _createSubject;
    final chapter = _createChapter;
    final grade = _createGrade ?? app.userProfile.grade;
    if (subject == null || chapter == null) {
      if (mounted) {
        setState(() {
          _availableCount = null;
          _countingAvailable = false;
        });
      }
      return;
    }
    setState(() => _countingAvailable = true);
    // TMA: count from boot-loaded question_bank_counts (0 D1).
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (!mounted) return;
    if (!app.hasQuestionBankCounts) {
      // Boot bank not in memory yet — leave null (don't block create with a false 0).
      setState(() {
        _availableCount = null;
        _countingAvailable = false;
      });
      return;
    }
    final available = app.countAvailableQuestions(
      subject: subject,
      grade: grade,
      chapter: chapter,
      subChapter: _createSubChapter,
    );
    final max = available.clamp(0, _maxQ);
    setState(() {
      _availableCount = available;
      _countingAvailable = false;
      if (available > 0) {
        final cap = max < _minQ ? _minQ : max;
        _questionCount = _questionCount.clamp(_minQ, cap);
      }
    });
  }

  DateTime get _resolvedStart => DateTime.now().add(startDelay(_startMinutes));

  Future<void> _createBattle() async {
    final app = ref.read(appControllerProvider);
    if (_createSubject == null || _createChapter == null) {
      app.showToast('Pick subject and chapter', type: ToastType.error);
      return;
    }
    if (_availableCount != null && _availableCount! < _minQ) {
      app.showToast(
        'Not enough questions in this chapter (need at least $_minQ).',
        type: ToastType.error,
      );
      return;
    }
    setState(() => _creating = true);
    final start = _resolvedStart;

    if (app.isAuthenticated) {
      try {
        final api = ref.read(apiClientProvider);
        final res = await api.post('/api/challenge/create', body: {
          'subject': _createSubject,
          'grade': _createGrade ?? app.userProfile.grade,
          'chapter': _createChapter,
          if (_createSubChapter != null && _createSubChapter!.isNotEmpty)
            'subChapter': _createSubChapter,
          'questionCount': _questionCount.clamp(_minQ, _maxSelectable),
          'startTime': start.toUtc().toIso8601String(),
          'duration': _durationMin,
          'credit_intent': 0,
        });
        final code = (res['challenge_id'] ?? res['code'] ?? '').toString();
        if (code.isNotEmpty) {
          final challenge = Map<String, dynamic>.from(res);
          challenge['challenge_id'] = code.toUpperCase();
          setState(() {
            _generatedCode = code.toUpperCase();
            _activeChallenge = challenge;
            _scheduledStart = start;
            _view = _ChallengeView.lobby;
          });
          app.showToast('Battle created');
          setState(() => _creating = false);
          return;
        }
      } on ApiException catch (e) {
        app.showToast(e.message, type: ToastType.error);
        setState(() => _creating = false);
        return;
      } catch (_) {
        setState(() => _creating = false);
        // Fall through to demo room only when unauthenticated.
      }
    }

    if (app.isAuthenticated) {
      setState(() => _creating = false);
      return;
    }

    // Demo code when unauthenticated / API unavailable
    final code = (100000 + Random().nextInt(900000)).toString();
    setState(() {
      _generatedCode = code;
      _activeChallenge = {
        'challenge_id': code,
        'subject': _createSubject,
        'grade': _createGrade ?? app.userProfile.grade,
        'chapter': _createChapter,
        'questionCount': _questionCount,
        'duration': _durationMin,
        'startTime': start.toUtc().toIso8601String(),
      };
      _scheduledStart = start;
      _view = _ChallengeView.lobby;
      _creating = false;
    });
    app.showToast('Demo room created');
  }

  Future<void> _joinBattle() async {
    final code = _joinCtrl.text.trim().toUpperCase();
    final app = ref.read(appControllerProvider);
    if (code.length < 4) {
      app.showToast('Enter a valid room code', type: ToastType.error);
      return;
    }

    if (app.isAuthenticated) {
      try {
        final api = ref.read(apiClientProvider);
        final joinRes = await api.post('/api/challenge/join', body: {
          'challenge_id': code,
          'credit_intent': PackCreditEstimates.challenge,
        });
        final challenge = Map<String, dynamic>.from(joinRes);
        challenge['challenge_id'] =
            (joinRes['challenge_id'] ?? code).toString().toUpperCase();
        if (joinRes['credit'] != null || joinRes['__creditCost'] != null) {
          unawaited(app.refreshCreditsIntoStore());
        }
        setState(() {
          _generatedCode = code;
          _activeChallenge = challenge;
          _view = _ChallengeView.lobby;
        });
        app.showToast('Joined room #$code');
        return;
      } on ApiException catch (e) {
        app.showToast(e.message, type: ToastType.error);
        return;
      }
    }

    setState(() {
      _generatedCode = code;
      _activeChallenge = {'challenge_id': code};
      _view = _ChallengeView.lobby;
    });
    app.showToast('Joined demo room #$code');
  }

  List<VlQuestion> _questionsFromChallengePayload(
    Map<String, dynamic>? challenge, {
    required String subjectKey,
    int? gradeHint,
  }) {
    final raw = challenge?['questions'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (e) => VlQuestion.fromJson(
            Map<String, dynamic>.from(e),
            subjectKey: subjectKey,
            gradeHint: gradeHint,
          ),
        )
        .where((q) => q.question.trim().isNotEmpty && q.options.isNotEmpty)
        .toList();
  }

  Future<void> _enterArena(String code) async {
    final app = ref.read(appControllerProvider);
    final subjectKey =
        app.selectedSubject?.key ??
        _activeChallenge?['subject']?.toString() ??
        _createSubject ??
        'biology';
    final gradeHint = int.tryParse('${_activeChallenge?['grade']}') ??
        _createGrade ??
        app.userProfile.grade;

    app.showToast('Loading battle pack…', type: ToastType.info);
    try {
      // Prefer in-memory pack from create/join (TMA: 0 extra D1).
      var questions = _questionsFromChallengePayload(
        _activeChallenge,
        subjectKey: subjectKey,
        gradeHint: gradeHint,
      );

      if (questions.isEmpty && app.isAuthenticated) {
        final packs = ref.read(questionPackServiceProvider);
        packs.syncAuth(app.authToken);
        questions = await packs.loadChallengePack(
          code,
          subjectKey: subjectKey,
          gradeHint: gradeHint,
        );
        unawaited(app.refreshCreditsIntoStore());
      } else if (questions.isEmpty && !app.isAuthenticated) {
        final packs = ref.read(questionPackServiceProvider);
        questions = await packs.loadChallengePack(
          code,
          subjectKey: subjectKey,
          gradeHint: gradeHint,
        );
      }

      if (questions.isEmpty) {
        throw PackLoadException('No questions available for this battle');
      }

      final challenge = Map<String, dynamic>.from(_activeChallenge ?? {});
      challenge['challenge_id'] = code.toUpperCase();
      challenge['questions'] = questions
          .map((q) => {
                'id': q.id,
                'question': q.question,
                'options': q.options,
                'correctIndex': q.correctAnswerIndex,
                'explanation': q.explanation,
                'subject': q.subject,
              })
          .toList();

      final qCount = int.tryParse('${challenge['questionCount']}') ??
          int.tryParse('${challenge['question_count']}') ??
          questions.length;

      app.startQuiz(
        subjectKey,
        questions,
        QuizType.battle,
        qCount,
        code,
        challenge,
      );
      setState(() {
        _section = _HubSection.menu;
        _view = _ChallengeView.main;
        _generatedCode = null;
        _scheduledStart = null;
        _activeChallenge = null;
      });
      app.setActiveTab(AppTab.study);
      app.showToast('Battle started · ${questions.length} Qs');
    } on PackLoadException catch (e) {
      app.showToast(e.message, type: ToastType.error);
    } catch (_) {
      app.showToast('Could not load battle pack', type: ToastType.error);
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ref.read(appControllerProvider).showToast('Code copied');
  }

  Widget _buildMenuView(AppController app) {
    return ListView(
      key: const ValueKey('community_menu_view'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        const Row(
          children: [
            Icon(Icons.sports_mma, size: 20, color: VlColors.accentBlue),
            SizedBox(width: 8),
            Text(
              'Community Hub',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.3,
                color: VlColors.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Challenge friends, duel rivals, join olympiads',
          style: TextStyle(fontSize: 12, color: VlColors.hint),
        ),
        const SizedBox(height: 16),
        _HubTile(
          icon: Icons.sports_mma,
          title: 'Challenge Friends',
          subtitle: 'Peer-to-peer battles with shareable room codes',
          accent: VlColors.accentBlue,
          onTap: () => setState(() {
            _section = _HubSection.challenges;
            _view = _ChallengeView.main;
          }),
        ),
        const SizedBox(height: 10),
        _HubTile(
          icon: Icons.military_tech_outlined,
          title: 'Olympiads',
          subtitle: 'Scheduled national competitions with live leaderboards',
          accent: VlColors.accentOrange,
          onTap: () => setState(() => _section = _HubSection.olympiads),
        ),
        const SizedBox(height: 10),
        const HeadToHeadHub(),
      ],
    );
  }

  Widget _buildChallengesMainView(AppController app) {
    return ListView(
      key: const ValueKey('challenges_main_view'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        BouncingPressable(
          onTap: () => setState(() {
            _section = _HubSection.menu;
            _view = _ChallengeView.main;
            _generatedCode = null;
          }),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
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
        _HubTile(
          icon: Icons.sports_mma,
          title: 'Create Battle',
          subtitle: 'Select subject, schedule starting EAT, and share link',
          accent: VlColors.accentBlue,
          onTap: () => setState(() {
            _view = _ChallengeView.create;
            _createGrade = app.userProfile.grade;
          }),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VlColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.tag, color: VlColors.accentOrange),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Enter Challenge Code',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: VlColors.text,
                          ),
                        ),
                        Text(
                          'Join using an alphanumeric code',
                          style:
                              TextStyle(fontSize: 11, color: VlColors.hint),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _joinCtrl,
                      textAlign: TextAlign.center,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 6,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 4,
                        color: VlColors.text,
                        fontFamily: 'monospace',
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'[A-Za-z0-9]')),
                        UpperCaseTextFormatter(),
                      ],
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '773910',
                        hintStyle: TextStyle(
                          color: VlColors.hint.withValues(alpha: 0.4),
                          letterSpacing: 4,
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.05),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.15)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.15)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _joinBattle,
                    style: FilledButton.styleFrom(
                      backgroundColor: VlColors.accentGreen,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 16),
                    ),
                    child: const Text('Join'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCreateBattleView(AppController app) {
    return ListView(
      key: const ValueKey('create_battle_view'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        BouncingPressable(
          onTap: () => setState(() => _view = _ChallengeView.main),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentGreen),
              SizedBox(width: 8),
              Text(
                'Back to Hub',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentGreen,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CreateBattleForm(
          grade: _createGrade!,
          subjectKey: _createSubject,
          chapterName: _createChapter,
          subChapterName: _createSubChapter,
          startMinutes: _startMinutes,
          durationMin: _durationMin,
          questionCount: _questionCount,
          creating: _creating,
          availableCount: _availableCount,
          countingAvailable: _countingAvailable,
          maxSelectable: _maxSelectable,
          grades: app.grades,
          subjects: app.subjectsForGrade(_createGrade!),
          chapters: _createSubject == null
              ? const <ChapterUnit>[]
              : app.chaptersFor(_createSubject!, _createGrade!),
          onGrade: (g) => setState(() {
            _createGrade = g;
            _createSubject = null;
            _createChapter = null;
            _createSubChapter = null;
            _availableCount = null;
          }),
          onSubject: (s) => setState(() {
            _createSubject = s;
            _createChapter = null;
            _createSubChapter = null;
            _availableCount = null;
          }),
          onChapter: (c) {
            setState(() {
              _createChapter = c;
              _createSubChapter = null;
            });
            Future.microtask(_refreshAvailableCount);
          },
          onSubChapter: (s) {
            setState(() => _createSubChapter = s);
            Future.microtask(_refreshAvailableCount);
          },
          onStartMinutes: (m) => setState(() => _startMinutes = m),
          onDuration: (m) => setState(() => _durationMin = m),
          onCount: (n) => setState(() => _questionCount = n),
          onCreate: _createBattle,
        ),
      ],
    );
  }

  Future<void> _shareChallengeInvite() async {
    final code = _generatedCode;
    if (code == null || _sharingInvite) return;
    final app = ref.read(appControllerProvider);
    if (!app.isAuthenticated) {
      app.showToast('Sign in to share', type: ToastType.error);
      return;
    }
    setState(() => _sharingInvite = true);
    try {
      final invite = await ref.read(apiClientProvider).createPeerChallengeInvite({
        'challengeId': code,
        'subject': _createSubject,
        'grade': _createGrade ?? app.userProfile.grade,
        'chapter': _createChapter,
        if (_createSubChapter != null && _createSubChapter!.isNotEmpty)
          'subChapter': _createSubChapter,
        'questionCount': _questionCount,
      });
      await openWorkerTelegramShare(invite);
      app.showToast('Link share opened');
    } catch (e) {
      // Same fallback the Mini App uses: t.me share sheet + Mini App startapp.
      try {
        await openTelegramUrl(
          telegramShareSheetUrl(
            miniAppStartLink('match_$code'),
            '⚔️ Join my VectorLab challenge!',
          ),
        );
        app.showToast('Link share opened');
      } catch (_) {
        app.showToast(
          e is ApiException ? e.message : 'Could not open Telegram share',
          type: ToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _sharingInvite = false);
    }
  }

  Widget _buildLobbyView(AppController app) {
    return ListView(
      key: const ValueKey('lobby_view'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _LobbyCard(
          code: _generatedCode!,
          scheduledStart: _scheduledStart,
          sharing: _sharingInvite,
          onCopy: () => _copyCode(_generatedCode!),
          onShare: _shareChallengeInvite,
          onBack: () => setState(() {
            _view = _ChallengeView.main;
            _generatedCode = null;
            _scheduledStart = null;
          }),
          onStart: () => _enterArena(_generatedCode!),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    if (app.takePendingOlympiadHub()) {
      _section = _HubSection.olympiads;
    }
    _createGrade ??= app.userProfile.grade;

    // When boot lands mid-create, re-sum available from in-memory bank.
    if (_view == _ChallengeView.create &&
        app.hasQuestionBankCounts &&
        _createSubject != null &&
        _createChapter != null &&
        !_bankRefreshArmed) {
      _bankRefreshArmed = true;
      Future.microtask(_refreshAvailableCount);
    }
    if (!app.hasQuestionBankCounts) _bankRefreshArmed = false;

    if (_section == _HubSection.olympiads) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: OlympiadHub(onBack: () => setState(() => _section = _HubSection.menu)),
      );
    }

    final Widget body;
    if (_section == _HubSection.menu) {
      body = _buildMenuView(app);
    } else {
      if (_view == _ChallengeView.main) {
        body = _buildChallengesMainView(app);
      } else if (_view == _ChallengeView.create) {
        body = _buildCreateBattleView(app);
      } else if (_view == _ChallengeView.lobby && _generatedCode != null) {
        body = _buildLobbyView(app);
      } else {
        body = const SizedBox.shrink();
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Community Hub',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: VlColors.text,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Challenge friends, duel head-to-head, or compete in Olympiads',
                style: TextStyle(fontSize: 12, color: VlColors.hint),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: body,
          ),
        ),
      ],
    );
  }
}

class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BouncingPressable(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: 0.15),
              accent == VlColors.accentOrange
                  ? VlColors.accentPurple.withValues(alpha: 0.10)
                  : VlColors.accentGreen.withValues(alpha: 0.08),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: 0.3)),
                ),
                child: Icon(icon, color: accent, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: VlColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 11, color: VlColors.hint),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateBattleForm extends StatelessWidget {
  const _CreateBattleForm({
    required this.grade,
    required this.subjectKey,
    required this.chapterName,
    required this.subChapterName,
    required this.startMinutes,
    required this.durationMin,
    required this.questionCount,
    required this.creating,
    required this.availableCount,
    required this.countingAvailable,
    required this.maxSelectable,
    required this.grades,
    required this.subjects,
    required this.chapters,
    required this.onGrade,
    required this.onSubject,
    required this.onChapter,
    required this.onSubChapter,
    required this.onStartMinutes,
    required this.onDuration,
    required this.onCount,
    required this.onCreate,
  });

  final int grade;
  final String? subjectKey;
  final String? chapterName;
  final String? subChapterName;
  final int startMinutes;
  final int durationMin;
  final int questionCount;
  final bool creating;
  final int? availableCount;
  final bool countingAvailable;
  final int maxSelectable;
  final List<int> grades;
  final List subjects;
  final List<ChapterUnit> chapters;
  final ValueChanged<int> onGrade;
  final ValueChanged<String> onSubject;
  final ValueChanged<String> onChapter;
  final ValueChanged<String?> onSubChapter;
  final ValueChanged<int> onStartMinutes;
  final ValueChanged<int> onDuration;
  final ValueChanged<int> onCount;
  final VoidCallback onCreate;

  List<String> get _subchapters {
    if (chapterName == null) return const [];
    for (final c in chapters) {
      if (c.title == chapterName) return c.topics;
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final sliderMax = (maxSelectable < 5 ? 5 : maxSelectable).toDouble();
    final sliderValue = questionCount.toDouble().clamp(5.0, sliderMax);
    final countLabel = countingAvailable
        ? 'Questions · counting…'
        : availableCount != null
            ? 'Questions · $questionCount · $availableCount available in bank'
            : 'Questions · $questionCount';
    final chapterTitles = chapters.map((c) => c.title).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Configure Battle Arena',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: VlColors.text,
            ),
          ),
          const SizedBox(height: 16),
          const Text('Grade',
              style: TextStyle(fontSize: 11, color: VlColors.hint)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final g in grades)
                _SelectChip(
                  label: 'G$g',
                  selected: grade == g,
                  onTap: () => onGrade(g),
                  color: VlColors.accentGreen,
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Text('Subject',
              style: TextStyle(fontSize: 11, color: VlColors.hint)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in subjects)
                _SelectChip(
                  label: SubjectMetaCatalog.of(s.key as String).label,
                  selected: subjectKey == s.key,
                  onTap: () => onSubject(s.key as String),
                  color: VlColors.accentBlue,
                ),
            ],
          ),
          if (chapterTitles.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Chapter',
                style: TextStyle(fontSize: 11, color: VlColors.hint)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: chapterName,
              isExpanded: true,
              dropdownColor: VlColors.card,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              items: [
                for (final c in chapterTitles)
                  DropdownMenuItem(
                    value: c,
                    child: Text(
                      c,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: const TextStyle(
                          fontSize: 12, color: VlColors.text),
                    ),
                  ),
              ],
              selectedItemBuilder: (context) => [
                for (final c in chapterTitles)
                  Text(
                    c,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: const TextStyle(fontSize: 12, color: VlColors.text),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onChapter(v);
              },
            ),
          ],
          if (_subchapters.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Subchapter (optional)',
                style: TextStyle(fontSize: 11, color: VlColors.hint)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: subChapterName ?? '',
              isExpanded: true,
              dropdownColor: VlColors.card,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('Any subchapter',
                      style: TextStyle(fontSize: 12, color: VlColors.hint)),
                ),
                for (final s in _subchapters)
                  DropdownMenuItem(
                    value: s,
                    child: Text(
                      s,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: const TextStyle(
                          fontSize: 12, color: VlColors.text),
                    ),
                  ),
              ],
              selectedItemBuilder: (context) => [
                const Text(
                  'Any subchapter',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: TextStyle(fontSize: 12, color: VlColors.hint),
                ),
                for (final s in _subchapters)
                  Text(
                    s,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: const TextStyle(fontSize: 12, color: VlColors.text),
                  ),
              ],
              onChanged: (v) {
                if (v == null || v.isEmpty) {
                  onSubChapter(null);
                } else {
                  onSubChapter(v);
                }
              },
            ),
          ],
          const SizedBox(height: 18),
          ChallengeScheduleFields(
            startMinutes: startMinutes,
            durationMinutes: durationMin,
            onStartMinutes: onStartMinutes,
            onDurationMinutes: onDuration,
          ),
          const SizedBox(height: 14),
          Text(countLabel,
              style: const TextStyle(fontSize: 11, color: VlColors.hint)),
          Slider(
            value: sliderValue,
            min: 5,
            max: sliderMax,
            divisions: (sliderMax - 5).round().clamp(1, 35),
            activeColor: VlColors.accentGreen,
            onChanged: countingAvailable ||
                    (availableCount != null && availableCount! < 5)
                ? null
                : (v) => onCount(v.round()),
          ),
          if (availableCount != null && availableCount! < 5)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'This chapter does not have enough questions yet.',
                style: TextStyle(fontSize: 11, color: VlColors.accentRed),
              ),
            ),
          FilledButton(
            onPressed: creating ||
                    countingAvailable ||
                    (availableCount != null && availableCount! < 5)
                ? null
                : onCreate,
            style: FilledButton.styleFrom(
              backgroundColor: VlColors.accentGreen,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: creating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Create battle'),
          ),
        ],
      ),
    );
  }
}

class _SelectChip extends StatelessWidget {
  const _SelectChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? color : Colors.white.withValues(alpha: 0.1),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: selected ? color : VlColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _LobbyCard extends StatelessWidget {
  const _LobbyCard({
    required this.code,
    required this.onCopy,
    required this.onShare,
    required this.onBack,
    required this.onStart,
    this.scheduledStart,
    this.sharing = false,
  });

  final String code;
  final DateTime? scheduledStart;
  final bool sharing;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onBack;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VlColors.accentGreen.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          const Text(
            'Room ready',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: VlColors.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            code,
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              letterSpacing: 6,
              color: VlColors.accentGreen,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Share this code with friends',
            style: TextStyle(fontSize: 12, color: VlColors.hint),
          ),
          if (scheduledStart != null) ...[
            const SizedBox(height: 6),
            Text(
              'Starts ${formatToEthiopianTime(scheduledStart!)}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: VlColors.accentOrange,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onCopy,
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Copy code'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: VlColors.text,
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: sharing ? null : onShare,
                  icon: const Icon(Icons.ios_share, size: 16),
                  label: Text(sharing ? 'Opening…' : 'Invite card'),
                  style: FilledButton.styleFrom(
                    backgroundColor: VlColors.accentBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onStart,
              style: FilledButton.styleFrom(
                backgroundColor: VlColors.accentGreen,
                foregroundColor: Colors.black,
              ),
              child: const Text('Enter arena'),
            ),
          ),
          TextButton(
            onPressed: onBack,
            child: const Text('Leave lobby',
                style: TextStyle(color: VlColors.hint)),
          ),
        ],
      ),
    );
  }
}
