import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../data/question_pack_service.dart';
import '../../data/subject_meta.dart';
import '../../models/app_tab.dart';
import '../../models/question.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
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
  int? _createGrade;
  String? _createSubject;
  String? _createChapter;
  int _durationMin = 15;
  int _questionCount = 10;
  bool _creating = false;

  @override
  void dispose() {
    _joinCtrl.dispose();
    super.dispose();
  }

  Future<void> _createBattle() async {
    final app = ref.read(appControllerProvider);
    if (_createSubject == null || _createChapter == null) {
      app.showToast('Pick subject and chapter', type: ToastType.error);
      return;
    }
    setState(() => _creating = true);

    if (app.isAuthenticated) {
      try {
        final api = ref.read(apiClientProvider);
        final res = await api.post('/api/challenge/create', body: {
          'subject': _createSubject,
          'grade': _createGrade ?? app.userProfile.grade,
          'chapter': _createChapter,
          'questionCount': _questionCount,
          'durationMinutes': _durationMin,
          'startDelayMs': 10000,
        });
        final code = (res['challenge_id'] ?? res['code'] ?? '').toString();
        if (code.isNotEmpty) {
          setState(() {
            _generatedCode = code.toUpperCase();
            _view = _ChallengeView.lobby;
          });
          app.showToast('Battle created');
          setState(() => _creating = false);
          return;
        }
      } on ApiException catch (e) {
        app.showToast(e.message, type: ToastType.error);
      } catch (_) {}
    }

    // Demo code when unauthenticated / API unavailable
    final code = (100000 + Random().nextInt(900000)).toString();
    setState(() {
      _generatedCode = code;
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
        await api.post('/api/challenge/join', body: {'challenge_id': code});
        setState(() {
          _generatedCode = code;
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
      _view = _ChallengeView.lobby;
    });
    app.showToast('Joined demo room #$code');
  }

  Future<void> _enterArena(String code) async {
    final app = ref.read(appControllerProvider);
    app.showToast('Loading battle pack…', type: ToastType.info);
    try {
      final packs = ref.read(questionPackServiceProvider);
      packs.authToken = app.authToken;
      final questions = await packs.loadChallengePack(code);
      app.startQuiz(
        app.selectedSubject?.key ?? 'biology',
        questions,
        QuizType.battle,
      );
      setState(() {
        _section = _HubSection.menu;
        _view = _ChallengeView.main;
        _generatedCode = null;
      });
      app.setActiveTab(AppTab.study);
      app.showToast('Battle started · ${questions.length} Qs');
    } on PackLoadException catch (e) {
      app.showToast(e.message, type: ToastType.error);
    } catch (_) {
      app.showToast('Could not load battle pack', type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    _createGrade ??= app.userProfile.grade;

    if (_section == _HubSection.olympiads) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        child: OlympiadHub(onBack: () => setState(() => _section = _HubSection.menu)),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        const Text(
          'Community Hub',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Challenge friends, duel head-to-head, or compete in Olympiads',
          style: TextStyle(fontSize: 12, color: VlColors.hint),
        ),
        const SizedBox(height: 16),
        if (_section == _HubSection.menu) ...[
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
        ] else if (_section == _HubSection.challenges) ...[
          GestureDetector(
            onTap: () => setState(() {
              _section = _HubSection.menu;
              _view = _ChallengeView.main;
              _generatedCode = null;
            }),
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
          if (_view == _ChallengeView.main) ...[
            _HubTile(
              icon: Icons.sports_mma,
              title: 'Create Battle',
              subtitle: 'Select subject, schedule start, and share link',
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
          ] else if (_view == _ChallengeView.create) ...[
            GestureDetector(
              onTap: () => setState(() => _view = _ChallengeView.main),
              child: const Row(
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
              durationMin: _durationMin,
              questionCount: _questionCount,
              creating: _creating,
              grades: app.grades,
              subjects: app.subjectsForGrade(_createGrade!),
              chapters: _createSubject == null
                  ? const []
                  : app
                      .chaptersFor(_createSubject!, _createGrade!)
                      .map((c) => c.title)
                      .toList(),
              onGrade: (g) => setState(() {
                _createGrade = g;
                _createSubject = null;
                _createChapter = null;
              }),
              onSubject: (s) => setState(() {
                _createSubject = s;
                _createChapter = null;
              }),
              onChapter: (c) => setState(() => _createChapter = c),
              onDuration: (m) => setState(() => _durationMin = m),
              onCount: (n) => setState(() => _questionCount = n),
              onCreate: _createBattle,
            ),
          ] else if (_view == _ChallengeView.lobby && _generatedCode != null) ...[
            _LobbyCard(
              code: _generatedCode!,
              onBack: () => setState(() {
                _view = _ChallengeView.main;
                _generatedCode = null;
              }),
              onStart: () => _enterArena(_generatedCode!),
            ),
          ],
        ],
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.25)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accent.withValues(alpha: 0.15),
                VlColors.accentGreen.withValues(alpha: 0.08),
              ],
            ),
          ),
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
    required this.durationMin,
    required this.questionCount,
    required this.creating,
    required this.grades,
    required this.subjects,
    required this.chapters,
    required this.onGrade,
    required this.onSubject,
    required this.onChapter,
    required this.onDuration,
    required this.onCount,
    required this.onCreate,
  });

  final int grade;
  final String? subjectKey;
  final String? chapterName;
  final int durationMin;
  final int questionCount;
  final bool creating;
  final List<int> grades;
  final List subjects;
  final List<String> chapters;
  final ValueChanged<int> onGrade;
  final ValueChanged<String> onSubject;
  final ValueChanged<String> onChapter;
  final ValueChanged<int> onDuration;
  final ValueChanged<int> onCount;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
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
          Row(
            children: [
              for (final g in grades.take(4)) ...[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _SelectChip(
                      label: 'G$g',
                      selected: grade == g,
                      onTap: () => onGrade(g),
                      color: VlColors.accentGreen,
                    ),
                  ),
                ),
              ],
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
          if (chapters.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Chapter',
                style: TextStyle(fontSize: 11, color: VlColors.hint)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: chapterName,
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
                for (final c in chapters)
                  DropdownMenuItem(
                    value: c,
                    child: Text(c,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: VlColors.text)),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onChapter(v);
              },
            ),
          ],
          const SizedBox(height: 14),
          Text('Duration · ${durationMin}m',
              style: const TextStyle(fontSize: 11, color: VlColors.hint)),
          Slider(
            value: durationMin.toDouble().clamp(5, 60),
            min: 5,
            max: 60,
            divisions: 11,
            activeColor: VlColors.accentBlue,
            onChanged: (v) => onDuration(v.round()),
          ),
          Text('Questions · $questionCount',
              style: const TextStyle(fontSize: 11, color: VlColors.hint)),
          Slider(
            value: questionCount.toDouble().clamp(5, 40),
            min: 5,
            max: 40,
            divisions: 7,
            activeColor: VlColors.accentGreen,
            onChanged: (v) => onCount(v.round()),
          ),
          FilledButton(
            onPressed: creating ? null : onCreate,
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
    required this.onBack,
    required this.onStart,
  });

  final String code;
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
          const SizedBox(height: 16),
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
