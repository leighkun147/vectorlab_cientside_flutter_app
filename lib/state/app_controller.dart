import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../core/config/api_config.dart';
import '../data/academic/academic_pack_client.dart';
import '../data/api_client.dart';
import '../data/chapters_repository.dart';
import '../data/credit_wallet.dart';
import '../data/exams_catalog_repository.dart' hide normalizeStudyStream;
import '../data/learn_pack_service.dart';
import '../data/local_profile_store.dart';
import '../data/question_bank_counts.dart';
import '../data/question_pack_service.dart';
import '../data/session_pending_queue.dart';
import '../data/session_storage.dart';
import '../data/study_plan.dart';
import '../data/subject_meta.dart';
import '../models/app_tab.dart';
import '../models/question.dart';
import '../models/study_models.dart';
import '../models/user_profile.dart';

final chaptersRepositoryProvider = Provider<ChaptersRepository>((ref) {
  return ChaptersRepository();
});

final questionPackServiceProvider = Provider<QuestionPackService>((ref) {
  return QuestionPackService();
});

final sessionStorageProvider = Provider<SessionStorage>((ref) {
  return SessionStorage();
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient();
});

final appControllerProvider = ChangeNotifierProvider<AppController>((ref) {
  final controller = AppController(
    ref.watch(chaptersRepositoryProvider),
    ref.watch(questionPackServiceProvider),
    ref.watch(sessionStorageProvider),
    ref.watch(apiClientProvider),
  );
  ref.watch(apiClientProvider).onSessionExpired =
      controller.handleSessionExpired;
  return controller;
});

/// Flutter equivalent of TMA `useAppStore` — navigation, study, quiz, profile, toast, auth.
class AppController extends ChangeNotifier {
  AppController(
    this._chapters,
    this._packs,
    this._sessionStorage,
    this._api, [
    SessionPendingQueue? pendingQueue,
  ]) : _pendingQueue = pendingQueue ?? SessionPendingQueue() {
    academicPackClient.creditGuard = _guardPackCredits;
  }

  final ChaptersRepository _chapters;
  final QuestionPackService _packs;
  final SessionStorage _sessionStorage;
  final ApiClient _api;
  final SessionPendingQueue _pendingQueue;
  final _uuid = const Uuid();
  final CreditWallet wallet = CreditWallet();
  final LocalProfileStore _localProfile = LocalProfileStore();
  Future<Map<String, dynamic>?>? _syncInFlight;
  bool channelGateVisible = false;
  String? profileSyncFlashKey;

  bool bootstrapped = false;
  bool demoMode = false;

  /// Guest already played the one sample head-to-head on this device.
  bool guestH2hUsed = false;

  /// Shown on the login screen when a guest action needs an account.
  String? signInContinueLine;

  /// Small card over the current screen. Confirming it opens the login screen.
  bool signInPromptOpen = false;

  /// Set for a fresh Play tester login so onboarding runs even if the shared row is complete.
  bool testerOnboardingRequired = false;

  static const _guestH2hPref = 'vl_guest_h2h_used';
  static const _testerOnboardedPref = 'vl_tester_onboarded';

  /// True while accepting a deep-link token until profile + onboarding are decided.
  bool authHydrating = false;

  /// Bumped on acceptAuth / signOut / auth clear so in-flight bootstrap cannot clobber a new login.
  int _authGeneration = 0;
  Timer? _telegramLoginTimeout;

  AppTab activeTab = AppTab.study;
  int selectedGrade = 12;
  SubjectInfo? selectedSubject;
  ChapterUnit? selectedChapter;
  StudyViewMode studyView = StudyViewMode.subjects;
  SheetTopic? sheetTopic;
  LearnSession? learnSession;

  /// Local learn completions keyed by `grade|subject|chapter` → topic labels.
  final Map<String, Set<String>> learnedByChapter = {};

  bool quizActive = false;
  bool examActive = false;
  bool quizShowSummary = false;
  bool examShowReview = false;

  String? examSubject;
  List<VlQuestion> examQuestions = [];
  int examCurrentIndex = 0;
  Map<int, int> examAnswers = {};
  int examTimeLimit = 3600;
  int examTimeLeft = 0;
  bool examLoading = false;
  String examLoadingLabel = '';

  /// `mock` | `practice` — TMA `examMode`.
  String examMode = 'mock';
  bool get isExamPractice => examMode == 'practice';

  String? sessionId;
  List<SessionAnswerEntry> sessionAnswerLog = [];
  List<VlQuestion> quizQuestions = [];
  int quizSessionLength = 0;
  int quizCurrentIndex = 0;
  int? quizSelectedOption;
  bool quizIsLocked = false;
  int quizScore = 0;
  int quizCorrectCount = 0;
  int quizWrongCount = 0;
  double quizTotalTime = 0;
  QuizType quizType = QuizType.sprint;
  String? quizSubjectKey;

  /// Challenge room code while in a battle quiz (for in-arena copy strip).
  String? activeChallengeCode;

  /// Full challenge create/join payload (questions, endTime, etc.) — TMA `activeChallenge`.
  Map<String, dynamic>? activeChallenge;

  bool sprintLoading = false;
  String? loadingTopic;
  String loadingLabel = '';

  String? authToken;
  String? userUid;

  /// In-memory boot blob (mirrors TMA store after `POST/GET /api/boot`).
  Map<String, dynamic>? economyCosts;
  Map<String, dynamic>? curriculum;
  Map<String, dynamic>? questionBankCounts;
  Map<String, dynamic>? bulkGrant;
  int? myRank;
  bool channelJoinEnforced = false;
  bool channelJoinRequired = false;
  String? channelUrl;

  UserProfile userProfile = const UserProfile(name: 'Student', streak: 1);

  /// Full `/api/credits` snapshot (TMA store `credits`) — drives CreditUsageBar.
  Map<String, dynamic>? creditsSnapshot;
  List<VlQuestion> vault = [];
  List<VlQuestion> savedQuestions = [];
  bool profileLibraryFocus = false;
  bool profileSettingsFocus = false;
  bool profileStudyPlanFocus = false;

  /// `path` = weekly map, `week` = today's sessions.
  String studyPlanView = 'path';
  bool studyPlanLoading = false;
  String? studyPlanError;
  Map<String, dynamic>? studyPlanDoc;
  Map<String, dynamic>? studyPlanMeta;
  String? studyPlanSlotKey;
  bool pendingOlympiadHub = false;

  /// True while the open learn/practice session came from the weekly plan.
  bool studySessionFromPlan = false;

  /// Fox hop played when the student returns to the weekly map after practice.
  int? studyPlanFoxFrom;
  int? studyPlanFoxTo;
  int? _pendingFoxFrom;
  int? _pendingFoxTo;
  int _studyPlanLoadGen = 0;
  bool _walletHydrated = false;
  int _walletEpoch = 0;
  Future<void> _walletWriteChain = Future<void>.value();
  dynamic _serverStudyPlanRaw;
  String? _planSessionChapter;
  String? _planSessionTopic;
  String? _planSessionSubjectKey;
  String? _planSessionSubjectLabel;
  int? _planSessionGrade;
  bool onboardingVisible = false;

  /// True while waiting for Telegram Login Widget deep-link callback.
  bool telegramLoginPending = false;

  /// Same Telegram account is hidden for 30 days. Restore keeps credits.
  bool accountPendingRestore = false;

  ToastMessage? toast;
  bool chaptersReady = false;
  String? chaptersError;

  /// Nested-screen back handlers (Exams category, Community hub, H2H, …).
  /// Handlers return true if they consumed the back press.
  final List<bool Function()> _backHandlers = [];
  DateTime? _lastExitBackAt;

  void pushBackHandler(bool Function() handler) {
    _backHandlers.add(handler);
  }

  void removeBackHandler(bool Function() handler) {
    _backHandlers.remove(handler);
  }

  /// Android / system back. Never signs the user out / never reveals login.
  /// Returns true if the press was consumed (stay in app).
  bool handleAndroidBack() {
    if (signInPromptOpen) {
      dismissSignInPrompt();
      return true;
    }
    if (onboardingVisible) {
      // OnboardingFlow consumes via its own step-back when registered.
      for (var i = _backHandlers.length - 1; i >= 0; i--) {
        if (_backHandlers[i]()) return true;
      }
      return true; // never exit app during onboarding
    }
    for (var i = _backHandlers.length - 1; i >= 0; i--) {
      if (_backHandlers[i]()) return true;
    }

    if (examActive) {
      abandonExam();
      return true;
    }
    if (examShowReview) {
      abandonExam(); // clears review too
      return true;
    }
    if (quizActive) {
      endQuiz();
      return true;
    }
    if (quizShowSummary) {
      endQuiz();
      return true;
    }
    if (learnSession != null) {
      closeLearnSession();
      return true;
    }
    if (sheetTopic != null) {
      clearSheetTopic();
      return true;
    }
    if (studyView == StudyViewMode.roadmap) {
      backToChapters();
      return true;
    }
    if (studyView == StudyViewMode.chapters) {
      backToSubjects();
      return true;
    }
    if (profileStudyPlanFocus) {
      profileStudyPlanFocus = false;
      notifyListeners();
      return true;
    }
    if (profileSettingsFocus || profileLibraryFocus) {
      profileSettingsFocus = false;
      profileLibraryFocus = false;
      notifyListeners();
      return true;
    }

    // Double-back within 2s exits the process — never pops to LoginScreen.
    final now = DateTime.now();
    if (_lastExitBackAt != null &&
        now.difference(_lastExitBackAt!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return true;
    }
    _lastExitBackAt = now;
    showToast('Press back again to exit', type: ToastType.info);
    return true;
  }

  bool get isAuthenticated =>
      authToken != null && authToken!.isNotEmpty && !demoMode;

  bool get isPlayTester => userUid == 'play_tester';

  /// Shell entry: signed-in or demo, and not mid login-hydration.
  bool get canEnterApp => (isAuthenticated || demoMode) && !authHydrating;

  Future<void> bootstrap() async {
    final gen = _authGeneration;
    try {
      var token = await _sessionStorage.readToken();
      var uid = await _sessionStorage.readUid();

      // Deep link may have landed while we were reading storage — prefer latest.
      if (_authGeneration != gen) {
        debugPrint('[VL] bootstrap: auth generation moved; skip restore');
      } else if (token != null && token.isNotEmpty) {
        token = await _sessionStorage.readToken();
        uid = await _sessionStorage.readUid();
        if (_authGeneration != gen) {
          debugPrint('[VL] bootstrap: auth generation moved after re-read');
        } else if (token != null && token.isNotEmpty) {
          await _applyAuth(token: token, uid: uid);
          try {
            // One read like TMA: users JOIN boot_config → memory.
            final boot = await _api.fetchBoot();
            if (_authGeneration != gen) {
              debugPrint('[VL] bootstrap: discard stale boot');
            } else {
              await applyBootPayload(boot, evaluateOnboarding: true);
            }
          } on ApiException catch (e) {
            if (_authGeneration != gen) {
              // New login already owns auth state.
            } else if (e.statusCode == 401) {
              await handleSessionExpired('Session expired. Sign in again.');
            } else {
              debugPrint('[VL] boot failed: $e');
              // Fallback: profile-only so shell can still open.
              try {
                final data = await _api.fetchProfile();
                final profile = data['profile'];
                if (profile is Map && _authGeneration == gen) {
                  final profileMap = Map<String, dynamic>.from(profile);
                  _applyProfileMap(profileMap);
                  final credits = profileMap['credits'];
                  if (credits is Map) {
                    creditsSnapshot = Map<String, dynamic>.from(credits);
                  }
                  await _absorbBootCredits();
                  if (_truthy(data['account_pending_deletion'])) {
                    accountPendingRestore = true;
                    onboardingVisible = false;
                  } else {
                    onboardingVisible = await _evaluateNeedsOnboarding(
                      isNewUser: false,
                    );
                  }
                }
              } catch (e2) {
                debugPrint('[VL] profile fallback: $e2');
              }
              await _loadCatalogsFallback();
            }
          } catch (e) {
            debugPrint('[VL] boot refresh: $e');
            await _loadCatalogsFallback();
          }
        }
      } else {
        final prefs = await SharedPreferences.getInstance();
        guestH2hUsed = prefs.getString(_guestH2hPref) == '1';
        if (_authGeneration == gen) {
          // Unsigned opens land in the app. Sign-in is a card on a real action.
          demoMode = true;
          onboardingVisible = false;
          userProfile = userProfile.copyWith(
            name: 'Guest',
            profileComplete: true,
            isFirstTime: false,
          );
          await prefs.setString('vl_demo_mode', '1');
        }
        await _loadCatalogsFallback();
      }

      if (isAuthenticated && _authGeneration == gen) {
        await _flushPendingSessions();
      }
    } catch (e) {
      debugPrint('[VL] bootstrap failed: $e');
      chaptersError ??= e.toString();
    }
    bootstrapped = true;
    notifyListeners();
  }

  /// Demo / unsigned: legacy versioned UI configs (boot requires JWT).
  Future<void> _loadCatalogsFallback() async {
    try {
      await _chapters.load();
      final grades = _chapters.grades();
      if (grades.isNotEmpty && !grades.contains(selectedGrade)) {
        selectedGrade = grades.contains(12) ? 12 : grades.last;
      }
      chaptersReady = true;
      chaptersError = null;
      debugPrint(
        '[VL] chapters fallback v=${_chapters.version} '
        'grades=$grades subjects@$selectedGrade=${_chapters.subjectsForGrade(selectedGrade).length}',
      );
    } catch (e) {
      chaptersError = e.toString();
      chaptersReady = false;
      debugPrint('[VL] chapters load failed: $e');
    }
    unawaited(() async {
      try {
        final cats = await examsCatalogRepository.load();
        debugPrint(
          '[VL] exams catalog warm v=${examsCatalogRepository.version} '
          'categories=${cats.length}',
        );
      } catch (e) {
        debugPrint('[VL] exams catalog warm failed: $e');
      }
    }());
  }

  /// Apply TMA-shaped boot JSON into memory (profile, credits, chapters, costs…).
  Future<void> applyBootPayload(
    Map<String, dynamic> boot, {
    bool evaluateOnboarding = false,
    bool? isNewUserOverride,
  }) async {
    final freshToken = boot['token']?.toString();
    if (freshToken != null && freshToken.isNotEmpty) {
      final profile = boot['profile'];
      final uid = profile is Map
          ? (profile['uid'] ?? boot['uid'] ?? userUid)?.toString()
          : (boot['uid'] ?? userUid)?.toString();
      await _sessionStorage.saveSession(token: freshToken, uid: uid);
      await _applyAuth(token: freshToken, uid: uid);
    }

    final profile = boot['profile'];
    if (profile is Map) {
      _applyProfileMap(Map<String, dynamic>.from(profile));
      final credits = profile['credits'];
      if (credits is Map) {
        creditsSnapshot = Map<String, dynamic>.from(credits);
      }
    }

    final ui = boot['uiConfigs'];
    Map<String, dynamic>? uiMap;
    if (ui is Map) {
      uiMap = Map<String, dynamic>.from(ui);
      final chapters = uiMap['chapters'];
      if (chapters is Map) {
        _chapters.hydrateFromBoot(Map<String, dynamic>.from(chapters));
        final grades = _chapters.grades();
        if (grades.isNotEmpty && !grades.contains(selectedGrade)) {
          selectedGrade = grades.contains(12) ? 12 : grades.last;
        }
        chaptersReady = _chapters.grades().isNotEmpty;
        chaptersError = chaptersReady ? null : 'Empty chapters from boot';
      }
      final exams = uiMap['exams_catalog'] ?? uiMap['exams'];
      if (exams is Map) {
        examsCatalogRepository.hydrateFromBoot(
          Map<String, dynamic>.from(exams),
        );
      }
    }

    // Boot may omit catalogs (empty boot_config) — fall back like demo.
    if (!chaptersReady || _chapters.grades().isEmpty) {
      await _loadCatalogsFallback();
    } else if (examsCatalogRepository.memoryCache == null) {
      unawaited(() async {
        try {
          await examsCatalogRepository.load();
        } catch (e) {
          debugPrint('[VL] exams post-boot load: $e');
        }
      }());
    }

    final costs = boot['economyCosts'] ?? boot['economy_costs'];
    economyCosts = costs is Map ? Map<String, dynamic>.from(costs) : null;

    final cur = boot['curriculum'];
    curriculum = cur is Map ? Map<String, dynamic>.from(cur) : null;
    if (curriculum == null && isAuthenticated && !demoMode) {
      curriculum = {
        'period': 'off_season',
        'effective_week_index': 0,
        'week_label': 'This week',
      };
    }

    // Prefer top-level question_bank_counts (TMA App.jsx); also accept uiConfigs.question_counts.
    final qbc =
        boot['question_bank_counts'] ??
        uiMap?['question_counts'] ??
        uiMap?['question_bank_counts'];
    if (qbc is Map) {
      questionBankCounts = Map<String, dynamic>.from(qbc);
    } else if (qbc is List && qbc.isNotEmpty && qbc.first is Map) {
      // Admin sometimes stores [{ version, grades }]
      questionBankCounts = Map<String, dynamic>.from(qbc.first as Map);
    }

    final bg = boot['bulk_grant'] ?? boot['bulkGrant'];
    bulkGrant = bg is Map ? Map<String, dynamic>.from(bg) : null;

    myRank = int.tryParse('${boot['my_rank'] ?? boot['myRank'] ?? ''}');
    if (_truthy(boot['account_pending_deletion'])) {
      accountPendingRestore = true;
      onboardingVisible = false;
    }
    channelJoinEnforced = _truthy(boot['channel_join_enforced']);
    channelJoinRequired = _truthy(boot['channel_join_required']);
    channelUrl =
        boot['channel_url']?.toString() ?? boot['channelUrl']?.toString();

    if (evaluateOnboarding) {
      final isNew = isNewUserOverride ?? _truthy(boot['isNewUser']);
      onboardingVisible = await _evaluateNeedsOnboarding(isNewUser: isNew);
    }

    final bankGrades = questionBankCounts?['grades'];
    final bankGradeKeys = bankGrades is Map ? bankGrades.keys.length : 0;
    debugPrint(
      '[VL] boot applied uid=$userUid chaptersReady=$chaptersReady '
      'chapterGrades=${_chapters.grades().length} '
      'exams=${examsCatalogRepository.memoryCache?.length ?? 0} '
      'bankGrades=$bankGradeKeys '
      'credits=${creditsSnapshot?['balance'] ?? creditsSnapshot?['available']}',
    );
    await _absorbBootCredits();
    _mergeServerStudyPlanProgress();
    notifyListeners();
    if (isAuthenticated && !demoMode) {
      unawaited(_resolveChannelGate());
      unawaited(loadStudyPlan());
    }
  }

  /// One wallet read or write at a time, so a boot reload cannot erase a
  /// session that finished while the file was being read.
  Future<T> _withWallet<T>(Future<T> Function() action) {
    final previous = _walletWriteChain;
    final gate = Completer<void>();
    _walletWriteChain = gate.future;
    return previous
        .then<void>((_) {}, onError: (_, _) {})
        .then((_) => action())
        .whenComplete(() {
          if (!gate.isCompleted) gate.complete();
        });
  }

  /// Layer the phone reserve on top of the D1 pool from boot. Same-month boot
  /// does not refill the local chunk.
  Future<void> _absorbBootCredits() async {
    final uid = userUid;
    final epoch = _walletEpoch;
    if (uid == null || uid.isEmpty || demoMode) return;
    await _withWallet(() async {
      if (epoch != _walletEpoch || userUid != uid || demoMode) return;
      await _localProfile.loadInto(wallet, uid);
      if (epoch != _walletEpoch || userUid != uid) {
        if (userUid != uid) wallet.resetMemory();
        return;
      }
      wallet.expireAvailableGrantIfNeeded();
      if (creditsSnapshot != null) {
        wallet.applyCreditReserveFromBoot(creditsSnapshot);
      }
      wallet.applyBulkGrantFromBoot(bulkGrant);
      _walletHydrated = true;
      _mergeServerStudyPlanProgress();
      if (epoch != _walletEpoch || userUid != uid) return;
      await _localProfile.save(wallet, uid);
    });
  }

  /// Signed-in profile always has a credits map so the remaining bar stays
  /// visible. Boot snapshot is preferred; otherwise the users-row balance.
  Map<String, dynamic>? get displayCredits {
    if (!isAuthenticated && !demoMode) return null;
    final snap = creditsSnapshot;
    final base =
        snap ??
        <String, dynamic>{
          'credits_balance': userProfile.creditsBalance,
          'tier_level': userProfile.tierLevel,
          'tier_label': userProfile.tierLevel == 'pro' ? 'Pro' : 'Free',
        };
    return wallet.creditsForDisplay(base);
  }

  static int _creditsBalanceFromProfile(Map<String, dynamic> p) {
    final top = int.tryParse('${p['credits_balance'] ?? ''}');
    if (top != null) return top;
    final nested = p['credits'];
    if (nested is Map) {
      return int.tryParse(
            '${nested['credits_balance'] ?? nested['tier_credits'] ?? nested['remaining'] ?? nested['balance'] ?? 0}',
          ) ??
          0;
    }
    return 0;
  }

  int get _dbCreditsBalance {
    final snap = creditsSnapshot;
    if (snap == null) return userProfile.creditsBalance;
    return int.tryParse(
          '${snap['credits_balance'] ?? snap['tier_credits'] ?? snap['balance'] ?? userProfile.creditsBalance}',
        ) ??
        userProfile.creditsBalance;
  }

  /// Queue name / grade / school onto the phone. The users row updates on profile sync.
  Future<void> queueProfileFields(Map<String, dynamic> fields) async {
    if (fields.isEmpty) return;
    wallet.queueProfileFields(fields);
    await _persistWallet();
    notifyListeners();
  }

  /// Local XP bag for the next profile sync. Does not UPDATE users.
  Future<void> recordSessionDelta({
    required int xpEarned,
    int sprintsDelta = 0,
    int correctCount = 0,
    int wrongCount = 0,
    String? sessionType,
  }) async {
    if (demoMode) return;
    wallet.applySessionDelta(
      xpEarned: xpEarned,
      sprintsDelta: sprintsDelta,
      correctCount: correctCount,
      wrongCount: wrongCount,
      sessionType: sessionType,
    );
    await _persistWallet();
    notifyListeners();
    unawaited(maybeFlushAfterCreditSpend());
  }

  Future<void> _persistWallet() async {
    final uid = userUid;
    final epoch = _walletEpoch;
    if (uid == null || uid.isEmpty || demoMode) return;
    await _withWallet(() async {
      if (epoch != _walletEpoch || userUid != uid || demoMode) return;
      await _localProfile.save(wallet, uid);
    });
  }

  /// Challenge / H2H available count from boot-loaded bank (0 D1) — TMA parity.
  int countAvailableQuestions({
    required String subject,
    required int grade,
    required String chapter,
    String? subChapter,
  }) {
    return countAvailableFromBank(
      bank: questionBankCounts,
      grade: grade,
      subject: subject,
      chapter: chapter,
      subChapter: subChapter,
    );
  }

  bool get hasQuestionBankCounts {
    final grades = questionBankCounts?['grades'];
    return grades is Map && grades.isNotEmpty;
  }

  /// After Login Widget deep-link: prefer one boot read; if Worker lacks
  /// `GET /api/boot` (404), fall back to profile + catalog assets so login
  /// still completes against older deployments.
  Future<void> hydrateFromBootAfterLogin({
    bool? isNewUserHint,
    String? telegramUsername,
    String? telegramDisplayName,
  }) async {
    Map<String, dynamic>? boot;
    try {
      boot = await _api.fetchBoot();
    } on ApiException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) {
        debugPrint(
          '[VL] GET /api/boot unavailable (${e.statusCode}); '
          'hydrating via profile + catalogs',
        );
        await _hydrateFromProfileAfterLogin(
          isNewUserHint: isNewUserHint,
          telegramUsername: telegramUsername,
          telegramDisplayName: telegramDisplayName,
        );
        return;
      }
      rethrow;
    }

    await applyBootPayload(
      boot,
      evaluateOnboarding: false,
      isNewUserOverride: isNewUserHint,
    );
    if (telegramUsername != null || telegramDisplayName != null) {
      applyTelegramIdentity(
        username: telegramUsername,
        displayName: telegramDisplayName,
      );
    }
    if (accountPendingRestore || _truthy(boot['account_pending_deletion'])) {
      accountPendingRestore = true;
      await completeAuthHydration(needsOnboarding: false);
      return;
    }
    final isNew =
        _truthy(isNewUserHint) ||
        _truthy(boot['isNewUser']) ||
        _truthy(boot['is_new_user']) ||
        _truthy(boot['is_first_time']) ||
        userProfile.isFirstTime;
    final needs = await _evaluateNeedsOnboarding(isNewUser: isNew);
    await completeAuthHydration(needsOnboarding: needs);
  }

  /// Profile + local/R2 catalogs when boot route is not deployed yet.
  Future<void> _hydrateFromProfileAfterLogin({
    bool? isNewUserHint,
    String? telegramUsername,
    String? telegramDisplayName,
  }) async {
    final data = await _api.fetchProfile();
    final profile = data['profile'];
    if (profile is Map) {
      _applyProfileMap(Map<String, dynamic>.from(profile));
      final credits = profile['credits'];
      if (credits is Map) {
        creditsSnapshot = Map<String, dynamic>.from(credits);
      }
    }
    await _loadCatalogsFallback();
    if (telegramUsername != null || telegramDisplayName != null) {
      applyTelegramIdentity(
        username: telegramUsername,
        displayName: telegramDisplayName,
      );
    }
    if (_truthy(data['account_pending_deletion'])) {
      accountPendingRestore = true;
      await completeAuthHydration(needsOnboarding: false);
      return;
    }
    final isNew = _truthy(isNewUserHint) || userProfile.isFirstTime;
    final needs = await _evaluateNeedsOnboarding(isNewUser: isNew);
    await completeAuthHydration(needsOnboarding: needs);
  }

  /// Clear the 30-day delete mark and keep the same row, credits, and progress.
  Future<void> restoreDeletedAccount() async {
    await _api.post('/api/user/account/restore');
    accountPendingRestore = false;
    notifyListeners();
    await hydrateFromBootAfterLogin();
  }

  Future<void> reloadChapters() async {
    chaptersError = null;
    chaptersReady = false;
    notifyListeners();
    try {
      await _chapters.load(forceRefresh: true);
      final grades = _chapters.grades();
      if (grades.isNotEmpty && !grades.contains(selectedGrade)) {
        selectedGrade = grades.contains(12) ? 12 : grades.last;
      }
      chaptersReady = true;
      chaptersError = null;
    } catch (e) {
      chaptersError = e.toString();
      chaptersReady = false;
    }
    notifyListeners();
  }

  Future<void> _applyAuth({required String token, String? uid}) async {
    authToken = token;
    userUid = uid;
    demoMode = false;
    signInContinueLine = null;
    _packs.syncAuth(token);
    _api.authToken = token;
    _syncCreditWaiver();
    unawaited(_clearGuestH2hLock());
  }

  void _applyProfileMap(Map<String, dynamic> p) {
    final tgId = int.tryParse('${p['telegramId'] ?? p['telegram_id'] ?? ''}');
    final fromUid = userUid != null && userUid!.startsWith('telegram_')
        ? int.tryParse(userUid!.substring('telegram_'.length))
        : null;
    userProfile = UserProfile(
      name: (p['name'] ?? userProfile.name).toString(),
      grade: int.tryParse('${p['grade']}') ?? userProfile.grade,
      xp: int.tryParse('${p['xp']}') ?? userProfile.xp,
      streak: int.tryParse('${p['streak']}') ?? userProfile.streak,
      accuracy: int.tryParse('${p['accuracy']}') ?? userProfile.accuracy,
      sprints: int.tryParse('${p['sprints']}') ?? userProfile.sprints,
      battlesWon: int.tryParse('${p['battlesWon']}') ?? userProfile.battlesWon,
      gender: p['gender']?.toString(),
      avatar: (p['avatar'] ?? 'initials').toString(),
      phoneNumber: p['phoneNumber']?.toString(),
      school: p['school']?.toString(),
      region: p['region']?.toString(),
      notificationsEnabled: _truthy(p['notificationsEnabled']),
      isFirstTime: _truthy(p['isFirstTime']) || _truthy(p['is_first_time']),
      profileComplete:
          _truthy(p['profileComplete']) || _truthy(p['profile_complete']),
      creditsBalance: _creditsBalanceFromProfile(p),
      tierLevel: (p['tier_level'] ?? 'free').toString(),
      telegramId: tgId ?? fromUid ?? userProfile.telegramId,
      telegramUsername:
          (p['telegramUsername'] ?? p['username'])?.toString() ??
          userProfile.telegramUsername,
      studyStream: normalizeStudyStream(
        (p['studyStream'] ?? p['study_stream'] ?? userProfile.studyStream)
            .toString(),
      ),
      achievements: p.containsKey('achievements')
          ? AchievementBadge.listFrom(p['achievements'])
          : userProfile.achievements,
    );
    selectedGrade = userProfile.grade;
    if (p.containsKey('studyPlanProgress')) {
      _serverStudyPlanRaw = p['studyPlanProgress'];
      if (_walletHydrated) _mergeServerStudyPlanProgress();
    }
    if (_walletHydrated && curriculum != null) {
      final lookup = StudyPlanLookup.resolve(
        grade: userProfile.grade,
        studyStream: userProfile.studyStream,
        curriculum: curriculum,
      );
      if (lookup != null && lookup.slotKey != studyPlanSlotKey) {
        unawaited(loadStudyPlan());
      }
    }
  }

  static bool _truthy(dynamic v) {
    if (v == true) return true;
    if (v == false || v == null) return false;
    if (v is num) return v != 0;
    final s = v.toString().trim().toLowerCase();
    return s == '1' || s == 'true' || s == 'yes';
  }

  void applyProfileFromApi(Map<String, dynamic> profile) {
    _applyProfileMap(profile);
    notifyListeners();
  }

  /// Pull the D1 unreserved pool. Display still adds the local reserved chunk.
  Future<Map<String, dynamic>?> refreshCreditsIntoStore() async {
    if (!isAuthenticated) return null;
    try {
      final data = await _api.fetchCredits();
      creditsSnapshot = data;
      userProfile = userProfile.copyWith(
        creditsBalance:
            int.tryParse(
              '${data['credits_balance'] ?? userProfile.creditsBalance}',
            ) ??
            userProfile.creditsBalance,
        tierLevel: (data['tier_level'] ?? userProfile.tierLevel).toString(),
      );
      notifyListeners();
      return displayCredits ?? data;
    } catch (e) {
      debugPrint('[VL] refreshCreditsIntoStore: $e');
      return null;
    }
  }

  Future<CreditReserveResult> reserveCreditsLocally(int cost) async {
    final amount = cost < 0 ? 0 : cost;
    if (amount <= 0) return const CreditReserveResult(ok: true);
    wallet.expireAvailableGrantIfNeeded();
    if (wallet.localSpendableRemaining() >= amount) {
      wallet.applyLocalCreditReservation(amount);
      await _persistWallet();
      notifyListeners();
      unawaited(maybeFlushAfterCreditSpend());
      return CreditReserveResult(ok: true, cost: amount);
    }
    if (wallet.shouldBlockReserveReload(_dbCreditsBalance)) {
      await _openCreditsExhausted();
      return const CreditReserveResult(
        ok: false,
        error: 'Insufficient Credits',
        depleted: true,
      );
    }
    final data = await flushProfileSync(
      reason: 'reserve_reload',
      reserveReload: true,
    );
    if (wallet.localSpendableRemaining() >= amount) {
      wallet.applyLocalCreditReservation(amount);
      await _persistWallet();
      notifyListeners();
      unawaited(maybeFlushAfterCreditSpend());
      return CreditReserveResult(ok: true, cost: amount);
    }
    if (data == null || data['deferred'] == true) {
      return CreditReserveResult(
        ok: false,
        error: data?['deferred'] == true
            ? 'Insufficient Credits'
            : 'Could not reload credits',
      );
    }
    final profile = data['profile'];
    final dbLeft = profile is Map
        ? int.tryParse(
                '${profile['credits'] is Map ? (profile['credits'] as Map)['credits_balance'] : profile['credits_balance']}',
              ) ??
              _dbCreditsBalance
        : _dbCreditsBalance;
    if (dbLeft <= 0 || data['credits_exhausted'] == true) {
      final resetAt =
          data['reset_at']?.toString() ??
          (profile is Map && profile['credits'] is Map
              ? (profile['credits'] as Map)['reset_at']?.toString()
              : null);
      wallet.markCreditReserveDepleted(resetAt);
      await _persistWallet();
      notifyListeners();
    }
    return const CreditReserveResult(ok: false, error: 'Insufficient Credits');
  }

  void releaseCreditsLocally(int cost) {
    if (cost <= 0) return;
    wallet.releaseLocalCreditReservation(cost);
    unawaited(_persistWallet());
    notifyListeners();
  }

  Future<Map<String, dynamic>> _guardPackCredits(
    int estimatedCost,
    Future<Map<String, dynamic>> Function() run,
  ) async {
    if (demoMode || !isAuthenticated || isPlayTester || estimatedCost <= 0) {
      return run();
    }
    final reserved = await reserveCreditsLocally(estimatedCost);
    if (!reserved.ok) {
      if (!reserved.depleted) {
        showToast(
          reserved.error ?? "You don't have enough credits to continue.",
          type: ToastType.error,
        );
      }
      throw PackLoadException(
        reserved.error ?? 'Insufficient Credits',
        code: 402,
      );
    }
    try {
      final result = await run();
      final chargedHeader = result['__creditCost'];
      if (chargedHeader != null && estimatedCost > 0) {
        final charged = int.tryParse('$chargedHeader') ?? estimatedCost;
        if (charged < estimatedCost) {
          releaseCreditsLocally(estimatedCost - charged);
        } else if (charged > estimatedCost) {
          final extra = await reserveCreditsLocally(charged - estimatedCost);
          if (!extra.ok) releaseCreditsLocally(estimatedCost);
        }
      }
      return result;
    } catch (e) {
      releaseCreditsLocally(estimatedCost);
      if (e is PackLoadException && e.code == 402 && !isPlayTester) {
        final resetAt = creditsSnapshot?['reset_at']?.toString();
        wallet.markCreditReserveDepleted(resetAt);
        await _persistWallet();
        await _openCreditsExhausted();
      }
      rethrow;
    }
  }

  Future<void> maybeFlushAfterCreditSpend() async {
    if (wallet.pendingCreditsSpent < creditSyncThreshold) return;
    final needPeel =
        wallet.localSpendableRemaining() <= 0 &&
        !wallet.shouldBlockReserveReload(_dbCreditsBalance);
    if (wallet.shouldBlockReserveReload(_dbCreditsBalance) && needPeel) return;
    await flushProfileSync(
      reason: needPeel ? 'threshold_reload' : 'threshold',
      reserveReload: needPeel,
      force: true,
    );
  }

  /// POST /api/profile/sync — same payload shape as the Mini App.
  Future<Map<String, dynamic>?> flushProfileSync({
    bool force = false,
    String reason = 'threshold',
    bool reserveReload = false,
  }) async {
    if (!isAuthenticated || demoMode) return null;
    final decision = wallet.resolveProfileSyncDecision(
      dbCreditsBalance: _dbCreditsBalance,
      force: force,
      reserveReload: reserveReload,
    );
    if (!decision.shouldSync) return null;
    if (decision.depletedBlock && decision.shouldPeel) return null;
    final inFlight = _syncInFlight;
    if (inFlight != null) return inFlight;

    final future = _flushProfileSyncBody(
      reason: reason,
      shouldPeel: decision.shouldPeel,
    );
    _syncInFlight = future;
    try {
      return await future;
    } finally {
      _syncInFlight = null;
    }
  }

  Future<Map<String, dynamic>?> _flushProfileSyncBody({
    required String reason,
    required bool shouldPeel,
  }) async {
    final epochAtSend = wallet.profileSyncEpoch;
    final payload = wallet.buildSyncPayload(reserveReload: shouldPeel);
    try {
      final data = await _api.syncProfile(payload);
      if (data['deferred'] == true) {
        debugPrint('[VL] profile sync deferred $reason');
        return data;
      }
      profileSyncFlashKey = 'sync-${DateTime.now().millisecondsSinceEpoch}';
      final profile = data['profile'];
      if (profile is Map) {
        final epochAdvanced = wallet.profileSyncEpoch > epochAtSend;
        if (!epochAdvanced) {
          _applyProfileMap(Map<String, dynamic>.from(profile));
        }
        final credits = profile['credits'];
        if (credits is Map) {
          creditsSnapshot = {
            ...?creditsSnapshot,
            ...Map<String, dynamic>.from(credits),
          };
        }
      }
      final chunk =
          int.tryParse(
            '${data['reserved_chunk'] ?? data['creditsApplied'] ?? 0}',
          ) ??
          0;
      if (shouldPeel || (data['month_reset'] == true && chunk > 0)) {
        final profileMap = profile is Map ? profile : const {};
        final credits = profileMap['credits'];
        wallet.applyReserveReload(
          chunk,
          meta: {
            'credits_balance': credits is Map
                ? credits['credits_balance']
                : profileMap['credits_balance'],
            'reset_at':
                data['reset_at'] ??
                (credits is Map ? credits['reset_at'] : null),
            'exhausted':
                shouldPeel && data['credits_exhausted'] == true && chunk == 0,
            'month_reset': data['month_reset'] == true && chunk > 0,
            'budget_month_key': credits is Map
                ? credits['budget_month_key']
                : null,
          },
        );
        if (credits is Map && creditsSnapshot != null) {
          final db = credits['credits_balance'];
          if (db != null) {
            creditsSnapshot = {...creditsSnapshot!, 'credits_balance': db};
          }
        }
      }
      if (wallet.profileSyncEpoch <= epochAtSend) {
        wallet.clearPendingSyncState();
      } else {
        wallet.acknowledgeSyncedPayload(payload);
      }
      final rank = int.tryParse('${data['my_rank'] ?? ''}');
      if (rank != null) myRank = rank;
      final syncedProfile = data['profile'];
      if (syncedProfile is Map && syncedProfile['achievements'] != null) {
        userProfile = userProfile.copyWith(
          achievements: AchievementBadge.listFrom(
            syncedProfile['achievements'],
          ),
        );
      }
      await _persistWallet();
      notifyListeners();
      return data;
    } catch (e) {
      debugPrint('[VL] profile sync error $reason $e');
      return null;
    }
  }

  Future<void> _openCreditsExhausted() async {
    showToast(
      "You don't have enough credits to continue.",
      type: ToastType.error,
    );
    final uri = Uri.parse('https://t.me/Vectorlabs_admin_bot');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[VL] support bot open failed: $e');
    }
  }

  Future<void> _resolveChannelGate() async {
    if (!isAuthenticated || demoMode || userUid == 'play_tester') {
      channelGateVisible = false;
      channelJoinRequired = false;
      return;
    }
    if (wallet.channelReceiptValid()) {
      channelGateVisible = false;
      channelJoinRequired = false;
      notifyListeners();
      return;
    }
    try {
      final data = await _api.verifyChannelMembership();
      final enforced = data['enforced'] == true || channelJoinEnforced;
      final joined = data['joined'] == true;
      final url = data['channel_url']?.toString();
      if (url != null && url.isNotEmpty) channelUrl = url;
      channelJoinEnforced = enforced;
      if (!enforced || joined) {
        if (joined && enforced) {
          wallet.writeChannelReceipt();
          await _persistWallet();
        }
        channelJoinRequired = false;
        channelGateVisible = false;
      } else {
        channelJoinRequired = true;
        channelGateVisible = true;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[VL] channel verify failed: $e');
    }
  }

  Future<String?> prepareChannelJoinUrl() async {
    var url = channelUrl ?? 'https://t.me/+ejQBcCNM4C8wZDM0';
    try {
      final prepared = await _api.prepareChannelJoin();
      final next = prepared['channel_url']?.toString();
      if (next != null && next.isNotEmpty) {
        url = next;
        channelUrl = next;
      }
    } catch (e) {
      debugPrint('[VL] channel prepare-join: $e');
    }
    return url;
  }

  /// Retries match the Mini App (approval can lag the webhook).
  Future<bool> confirmChannelJoined() async {
    const delays = [0, 700, 1400, 2200];
    Map<String, dynamic>? data;
    for (final ms in delays) {
      if (ms > 0) await Future<void>.delayed(Duration(milliseconds: ms));
      data = await _api.verifyChannelMembership();
      if (data['joined'] == true) break;
    }
    if (data?['joined'] != true) return false;
    wallet.writeChannelReceipt();
    channelJoinRequired = false;
    channelGateVisible = false;
    await _persistWallet();
    notifyListeners();
    return true;
  }

  /// Apply Telegram OAuth identity (username handle + display name).
  /// Mirrors TMA: `@username` is the handle; `name` is Telegram first(+last).
  void applyTelegramIdentity({String? username, String? displayName}) {
    final handle = username?.trim();
    final tgName = displayName?.trim();
    var next = userProfile;
    if (handle != null && handle.isNotEmpty) {
      next = next.copyWith(telegramUsername: handle);
    }
    if (tgName != null &&
        tgName.isNotEmpty &&
        _isPlaceholderDisplayName(next.name)) {
      next = next.copyWith(name: tgName);
    } else if (_isPlaceholderDisplayName(next.name) &&
        handle != null &&
        handle.isNotEmpty) {
      // Last resort before Worker passes `name` in the deep link.
      next = next.copyWith(name: handle);
    }
    if (next != userProfile) {
      userProfile = next;
      notifyListeners();
    }
  }

  static bool _isPlaceholderDisplayName(String? name) {
    final s = (name ?? '').trim();
    return s.isEmpty || s.toLowerCase() == 'student';
  }

  Future<void> acceptAuthResponse(
    Map<String, dynamic> data, {
    bool keepHydrating = false,
  }) async {
    final token = data['token']?.toString();
    if (token == null || token.isEmpty) {
      throw ApiException('No token in auth response');
    }
    _authGeneration++;
    _telegramLoginTimeout?.cancel();
    authHydrating = true;

    final profile = data['profile'];
    final uid = profile is Map
        ? (profile['uid'] ?? data['uid'])?.toString()
        : data['uid']?.toString();

    await _sessionStorage.saveSession(token: token, uid: uid);
    await _applyAuth(token: token, uid: uid);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('vl_demo_mode');
    if (profile is Map) {
      _applyProfileMap(Map<String, dynamic>.from(profile));
      if (_truthy(data['account_pending_deletion']) ||
          _truthy(data['pending'])) {
        accountPendingRestore = true;
        onboardingVisible = false;
      } else {
        onboardingVisible = await _evaluateNeedsOnboarding(
          isNewUser: _truthy(data['isNewUser']),
        );
      }
      authHydrating = keepHydrating;
    } else {
      // Deep-link token-only callback — wait for /api/user/profile before shell.
      onboardingVisible = false;
      final uname = data['username']?.toString();
      final name = data['name']?.toString();
      applyTelegramIdentity(username: uname, displayName: name);
    }
    demoMode = false;
    telegramLoginPending = false;

    notifyListeners();
  }

  /// Call after post-login boot hydrate decides onboarding.
  Future<void> completeAuthHydration({required bool needsOnboarding}) async {
    if (needsOnboarding) {
      onboardingVisible = true;
    } else {
      onboardingVisible = false;
    }
    authHydrating = false;
    notifyListeners();
    // Credits already in creditsSnapshot from boot; refresh only if missing.
    if (creditsSnapshot == null) {
      unawaited(refreshCreditsIntoStore());
    }
    unawaited(_flushPendingSessions(silent: true));
  }

  /// Abort a half-finished deep-link accept (profile failed).
  Future<void> abortAuthHydration(String message) async {
    _authGeneration++;
    _telegramLoginTimeout?.cancel();
    await _resetClientAuthState();
    showToast(message, type: ToastType.error);
  }

  /// TMA-aligned gate: full overlay only for new / first-time users.
  /// Returning users with gaps get a settings nudge, not the overlay.
  /// Play tester logins always onboard, even though the shared row is pre-filled.
  Future<bool> _evaluateNeedsOnboarding({required bool isNewUser}) async {
    if (isPlayTester) {
      if (testerOnboardingRequired) return true;
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_testerOnboardedPref) != '1';
    }
    final tgId =
        userProfile.telegramId?.toString() ??
        (userUid != null && userUid!.startsWith('telegram_')
            ? userUid!.substring('telegram_'.length)
            : null);
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = tgId != null && tgId.isNotEmpty
        ? 'vl_onboarded_$tgId'
        : null;
    final cachedOnboarded =
        cacheKey != null && prefs.getString(cacheKey) == '1';
    final isFirstTime = userProfile.isFirstTime;

    if (isNewUser || isFirstTime) {
      // New / wiped account — never trust a stale local onboarded flag.
      if (cacheKey != null) await prefs.remove(cacheKey);
      return true;
    }

    if (cachedOnboarded || userProfile.profileComplete) {
      if (cacheKey != null) await prefs.setString(cacheKey, '1');
      return false;
    }

    // Telegram login created a row, but the account was never set up.
    final phone = (userProfile.phoneNumber ?? '').trim();
    final gender = (userProfile.gender ?? '').trim();
    final freshTelegram =
        userUid != null &&
        userUid!.startsWith('telegram_') &&
        phone.isEmpty &&
        gender.isEmpty;
    if (freshTelegram && !cachedOnboarded) return true;

    // Incomplete returning profile — nudge via settings, not full overlay.
    return false;
  }

  Future<bool> evaluateNeedsOnboardingPublic({required bool isNewUser}) =>
      _evaluateNeedsOnboarding(isNewUser: isNewUser);

  Future<void> markOnboardedLocally() async {
    if (isPlayTester) {
      testerOnboardingRequired = false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_testerOnboardedPref, '1');
      return;
    }
    final tgId =
        userProfile.telegramId?.toString() ??
        (userUid != null && userUid!.startsWith('telegram_')
            ? userUid!.substring('telegram_'.length)
            : null);
    if (tgId == null || tgId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('vl_onboarded_$tgId', '1');
  }

  void beginTelegramLogin() {
    telegramLoginPending = true;
    _telegramLoginTimeout?.cancel();
    _telegramLoginTimeout = Timer(const Duration(minutes: 8), () {
      if (!telegramLoginPending) return;
      cancelTelegramLogin();
      showToast('Sign-in timed out. Try again.', type: ToastType.error);
    });
    notifyListeners();
  }

  void cancelTelegramLogin() {
    _telegramLoginTimeout?.cancel();
    telegramLoginPending = false;
    notifyListeners();
  }

  Future<void> handleSessionExpired(String message) async {
    _authGeneration++;
    _telegramLoginTimeout?.cancel();
    await _resetClientAuthState();
    showToast(message, type: ToastType.error);
    notifyListeners();
  }

  /// Ask with a small card. The login screen opens only after they confirm.
  Future<void> requestSignIn() async {
    if (signInPromptOpen) return;
    if (!demoMode && (authToken == null || authToken!.isEmpty)) return;
    signInPromptOpen = true;
    notifyListeners();
  }

  void dismissSignInPrompt() {
    if (!signInPromptOpen) return;
    signInPromptOpen = false;
    notifyListeners();
  }

  /// Leave the guest shell and show the login screen (Telegram and tester code).
  Future<void> confirmSignInPrompt() async {
    signInPromptOpen = false;
    signInContinueLine = 'Sign in to continue';
    demoMode = false;
    authHydrating = false;
    onboardingVisible = false;
    telegramLoginPending = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('vl_demo_mode');
    notifyListeners();
  }

  Future<void> markGuestH2hUsed() async {
    if (guestH2hUsed) return;
    guestH2hUsed = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_guestH2hPref, '1');
    notifyListeners();
  }

  Future<void> _clearGuestH2hLock() async {
    guestH2hUsed = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_guestH2hPref);
  }

  void _syncCreditWaiver() {
    final waive = isPlayTester;
    _packs.setWaiveCredits(waive);
    learnPackService.setWaiveCredits(waive);
  }

  Future<void> enterDemoMode({
    String displayName = 'Guest',
  }) async {
    signInContinueLine = null;
    // Called after a short UI delay from the login button so we are past the
    // gesture frame (sync notify mid-tap blanked Skia/CanvasKit on some GPUs).
    await _resetClientAuthState(preserveDemoPrefs: true);
    demoMode = true;
    telegramLoginPending = false;
    onboardingVisible = false;
    authHydrating = false;
    activeTab = AppTab.study;
    studyView = StudyViewMode.subjects;
    selectedSubject = null;
    userProfile = userProfile.copyWith(
      name: displayName,
      profileComplete: true,
      isFirstTime: false,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('vl_demo_mode', '1');
    notifyListeners();
    unawaited(_loadCatalogsFallback());
  }

  /// Shared Play tester account. Password is checked by the Worker; a match
  /// returns the same JWT shape as Telegram login for `users.uid = play_tester`.
  Future<void> loginWithPlayTester(String password) async {
    final digits = password.trim();
    if (!RegExp(r'^\d{8}$').hasMatch(digits)) {
      throw ApiException(
        'Tester password must be 8 digits.',
        statusCode: 400,
      );
    }

    testerOnboardingRequired = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_testerOnboardedPref);
    authHydrating = true;
    telegramLoginPending = false;
    notifyListeners();
    try {
      final data = await _api.playTesterLogin(digits);
      await acceptAuthResponse(data, keepHydrating: true);
      try {
        await hydrateFromBootAfterLogin(
          isNewUserHint: _truthy(data['isNewUser']) ? true : false,
        );
      } catch (e) {
        debugPrint('[VL] tester boot: $e');
        await abortAuthHydration(
          'Could not load the tester account. Try again.',
        );
        return;
      }
      showToast('Signed in as tester');
    } on ApiException {
      if (!isAuthenticated) {
        authHydrating = false;
        notifyListeners();
      }
      rethrow;
    } catch (e) {
      if (!isAuthenticated) {
        authHydrating = false;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> signOut() async {
    _authGeneration++;
    _telegramLoginTimeout?.cancel();
    await _resetClientAuthState();
    notifyListeners();
  }

  /// Wipe in-memory auth so the next login cannot inherit quiz, vault, or
  /// navigation. Unsynced XP stays in the per-account file and session queue.
  Future<void> _resetClientAuthState({
    bool preserveDemoPrefs = false,
  }) async {
    _walletEpoch++;
    userUid = null;
    await _withWallet(() async {
      wallet.resetMemory();
      _walletHydrated = false;
    });
    await _sessionStorage.clear();
    if (!preserveDemoPrefs) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('vl_demo_mode');
    }

    authToken = null;
    demoMode = false;
    signInPromptOpen = false;
    telegramLoginPending = false;
    authHydrating = false;
    onboardingVisible = false;
    accountPendingRestore = false;
    profileLibraryFocus = false;
    profileSettingsFocus = false;
    profileStudyPlanFocus = false;
    studyPlanView = 'path';
    studyPlanLoading = false;
    studyPlanError = null;
    studyPlanDoc = null;
    studyPlanMeta = null;
    studyPlanSlotKey = null;
    pendingOlympiadHub = false;
    studySessionFromPlan = false;
    studyPlanFoxFrom = null;
    studyPlanFoxTo = null;
    _pendingFoxFrom = null;
    _pendingFoxTo = null;
    _serverStudyPlanRaw = null;
    creditsSnapshot = null;
    economyCosts = null;
    curriculum = null;
    questionBankCounts = null;
    bulkGrant = null;
    myRank = null;
    channelJoinEnforced = false;
    channelJoinRequired = false;
    channelGateVisible = false;
    channelUrl = null;
    profileSyncFlashKey = null;
    wallet.resetMemory();
    _packs.syncAuth(null);
    _packs.setWaiveCredits(false);
    learnPackService.setWaiveCredits(false);
    _api.authToken = null;
    _packs.clearCaches();

    quizActive = false;
    examActive = false;
    quizShowSummary = false;
    examShowReview = false;
    examQuestions = [];
    examAnswers = {};
    examCurrentIndex = 0;
    examSubject = null;
    quizQuestions = [];
    quizCurrentIndex = 0;
    quizSelectedOption = null;
    quizIsLocked = false;
    quizScore = 0;
    quizCorrectCount = 0;
    quizWrongCount = 0;
    quizTotalTime = 0;
    sessionAnswerLog = [];
    sessionId = null;
    activeChallengeCode = null;
    activeChallenge = null;
    sprintLoading = false;
    loadingTopic = null;
    loadingLabel = '';

    vault = [];
    savedQuestions = [];

    activeTab = AppTab.study;
    selectedSubject = null;
    selectedChapter = null;
    sheetTopic = null;
    learnSession = null;
    studyView = StudyViewMode.subjects;
    selectedGrade = 12;
    userProfile = const UserProfile(name: 'Student', streak: 1);
    _backHandlers.clear();
  }

  List<int> get grades => _chapters.grades();

  List<SubjectInfo> subjectsForSelectedGrade() =>
      subjectsForGrade(selectedGrade);

  List<ChapterUnit> chaptersForSelectedSubject() {
    final subject = selectedSubject;
    if (subject == null) return const [];
    return _chapters.chaptersFor(subject.key, selectedGrade);
  }

  List<ChapterUnit> chaptersFor(String subjectKey, int grade) =>
      _chapters.chaptersFor(subjectKey, grade);

  List<SubjectInfo> subjectsForGrade(int grade) {
    final all = _chapters.subjectsForGrade(grade);
    if (!isAuthenticated) return all;
    if (!isStreamGrade(grade)) return all;
    final stream = normalizeStudyStream(userProfile.studyStream);
    if (stream == 'default') return all;
    return [
      for (final subject in all)
        if (subjectMatchesStream(subject.key, stream)) subject,
    ];
  }

  void setActiveTab(AppTab tab) {
    if (activeTab == tab) return;
    // Leaving Profile clears sticky library/settings subviews (TMA clears focus).
    if (activeTab == AppTab.profile && tab != AppTab.profile) {
      profileLibraryFocus = false;
      profileSettingsFocus = false;
      profileStudyPlanFocus = false;
    }
    activeTab = tab;
    notifyListeners();
  }

  /// Study/exams browse grade only — do not rewrite [userProfile.grade].
  /// H2H/matchmake use the server profile grade; mutating it here caused
  /// available-count (local grade) vs Find rival (DB grade) mismatches.
  void setSelectedGrade(int grade) {
    selectedGrade = grade;
    selectedSubject = null;
    selectedChapter = null;
    sheetTopic = null;
    learnSession = null;
    studyView = StudyViewMode.subjects;
    notifyListeners();
  }

  /// Account/onboarding grade — updates profile + aligns study browse grade.
  void setAccountGrade(int grade) {
    userProfile = userProfile.copyWith(grade: grade);
    selectedGrade = grade;
    selectedSubject = null;
    selectedChapter = null;
    sheetTopic = null;
    learnSession = null;
    studyView = StudyViewMode.subjects;
    notifyListeners();
    unawaited(loadStudyPlan());
  }

  /// Account stream for grades 11–12. Study and Exams list only that stream.
  void setAccountStream(String stream) {
    final next = normalizeStudyStream(stream);
    if (next == 'default') return;
    userProfile = userProfile.copyWith(studyStream: next);
    selectedSubject = null;
    selectedChapter = null;
    sheetTopic = null;
    learnSession = null;
    studyView = StudyViewMode.subjects;
    notifyListeners();
    unawaited(loadStudyPlan());
  }

  void openSubject(SubjectInfo subject) {
    selectedSubject = subject;
    selectedChapter = null;
    sheetTopic = null;
    studyView = StudyViewMode.chapters;
    notifyListeners();
  }

  void openChapterRoadmap(ChapterUnit chapter) {
    selectedChapter = chapter;
    sheetTopic = null;
    studyView = StudyViewMode.roadmap;
    notifyListeners();
  }

  void backToChapters() {
    selectedChapter = null;
    sheetTopic = null;
    studyView = StudyViewMode.chapters;
    notifyListeners();
  }

  void backToSubjects() {
    selectedSubject = null;
    selectedChapter = null;
    sheetTopic = null;
    studyView = StudyViewMode.subjects;
    notifyListeners();
  }

  void setSheetTopic(SheetTopic? topic) {
    sheetTopic = topic;
    notifyListeners();
  }

  void clearSheetTopic() {
    sheetTopic = null;
    notifyListeners();
  }

  String _learnChapterKey(String chapter) {
    final subject = selectedSubject?.key ?? '';
    return '$selectedGrade|$subject|$chapter';
  }

  Set<String> completedLabelsForChapter(String chapter) {
    return learnedByChapter[_learnChapterKey(chapter)] ?? const {};
  }

  Map<String, Set<String>> completedByChapterForSubject() {
    final subject = selectedSubject?.key ?? '';
    final prefix = '$selectedGrade|$subject|';
    final out = <String, Set<String>>{};
    for (final e in learnedByChapter.entries) {
      if (e.key.startsWith(prefix)) {
        out[e.key.substring(prefix.length)] = e.value;
      }
    }
    return out;
  }

  void markTopicLearned({required String chapter, required String topic}) {
    final key = _learnChapterKey(chapter);
    final set = learnedByChapter.putIfAbsent(key, () => <String>{});
    set.add(topic);
    notifyListeners();
  }

  void closeLearnSession() {
    learnSession = null;
    sprintLoading = false;
    loadingTopic = null;
    loadingLabel = '';
    notifyListeners();
  }

  void awardLearnXp(int xp) {
    if (xp <= 0) return;
    userProfile = userProfile.copyWith(xp: userProfile.xp + xp);
    notifyListeners();
  }

  Future<void> startLearn({
    required String chapter,
    required String topic,
    String? hubFolder,
    bool nested = false,
    bool fromPlan = false,
  }) async {
    if (sprintLoading) return;
    if (!isAuthenticated) {
      await requestSignIn();
      return;
    }
    final subjectKey = selectedSubject?.key ?? 'biology';
    final subjectLabel = SubjectMetaCatalog.of(subjectKey).label;
    _rememberPlanSession(
      chapter: chapter,
      topic: topic,
      subjectKey: subjectKey,
      subjectLabel: subjectLabel,
      grade: selectedGrade,
    );
    final topicKey = '$chapter::$topic::learn';

    sheetTopic = null;
    sprintLoading = true;
    loadingTopic = topicKey;
    loadingLabel = topic;
    studySessionFromPlan = fromPlan;
    notifyListeners();

    try {
      learnPackService.syncAuth(authToken);
      final cards = await learnPackService.loadLearnCards(
        grade: selectedGrade,
        subjectKey: subjectKey,
        subjectLabel: subjectLabel,
        unit: chapter,
        topic: topic,
        hubFolder: hubFolder,
        nested: nested,
        topics: selectedChapter?.topicNodes,
      );
      unawaited(refreshCreditsIntoStore());
      learnSession = LearnSession(
        cards: cards,
        topic: topic,
        chapter: chapter,
        grade: selectedGrade,
        subjectKey: subjectKey,
        subjectLabel: subjectLabel,
        chapterTopics: selectedChapter?.topicNodes ?? const [],
        hubFolder: hubFolder,
        nested: nested,
        fromPlan: fromPlan,
      );
      if (cards.isEmpty) {
        showToast('No learning cards for this topic', type: ToastType.info);
      }
    } on PackLoadException catch (e) {
      if (e.code == 402 && !isPlayTester) {
        showToast(
          e.message.isNotEmpty
              ? e.message
              : "You don't have enough credits to continue.",
          type: ToastType.error,
        );
      } else if (e.code == 404) {
        learnSession = LearnSession(
          cards: const [],
          topic: topic,
          chapter: chapter,
          grade: selectedGrade,
          subjectKey: subjectKey,
          subjectLabel: subjectLabel,
          chapterTopics: selectedChapter?.topicNodes ?? const [],
          hubFolder: hubFolder,
          nested: nested,
          fromPlan: fromPlan,
        );
      } else {
        showToast(
          e.message.isNotEmpty ? e.message : 'Could not load learning cards.',
          type: ToastType.error,
        );
      }
    } catch (e) {
      showToast('Could not load learning cards.', type: ToastType.error);
      debugPrint('[VL] startLearn failed: $e');
    } finally {
      sprintLoading = false;
      loadingTopic = null;
      loadingLabel = '';
      notifyListeners();
    }
  }

  void setAuthToken(String? token) {
    authToken = token;
    _packs.syncAuth(token);
    _api.authToken = token;
    learnPackService.syncAuth(token);
    _syncCreditWaiver();
    notifyListeners();
  }

  StudyPlanLookup? get studyPlanLookup => StudyPlanLookup.resolve(
    grade: userProfile.grade,
    studyStream: userProfile.studyStream,
    curriculum: curriculum,
  );

  Map<String, dynamic>? get studyPlanWeek =>
      currentWeek(studyPlanDoc, studyPlanLookup?.weekIndex ?? 0);

  List<StudyPlanTopic> get studyPlanTopics => flattenPlanTopics(studyPlanWeek);

  int get studyPlanCursor {
    final progress = StudyPlanProgress.tryParse(wallet.studyPlanProgress);
    final slot = studyPlanSlotKey ?? studyPlanLookup?.slotKey;
    final week = studyPlanLookup?.weekIndex ?? 0;
    if (progress == null || slot == null) return 0;
    if (progress.slotKey != slot || progress.weekIndex != week) return 0;
    return progress.index;
  }

  void setProfileStudyPlanFocus(bool value) {
    profileStudyPlanFocus = value;
    notifyListeners();
  }

  void setStudyPlanView(String value) {
    studyPlanView = value == 'week' ? 'week' : 'path';
    notifyListeners();
  }

  bool takePendingOlympiadHub() {
    if (!pendingOlympiadHub) return false;
    pendingOlympiadHub = false;
    return true;
  }

  void openOlympiadFromPlan() {
    pendingOlympiadHub = true;
    if (activeTab != AppTab.community) {
      setActiveTab(AppTab.community);
    } else {
      notifyListeners();
    }
  }

  void clearStudyPlanFoxRun() {
    if (studyPlanFoxFrom == null && studyPlanFoxTo == null) return;
    studyPlanFoxFrom = null;
    studyPlanFoxTo = null;
    notifyListeners();
  }

  /// Quiz summary → profile map. Plays the fox hop if this session advanced the week.
  void returnToStudyPlan() {
    final hop = _pendingFoxFrom != null && _pendingFoxTo != null;
    if (hop) {
      studyPlanFoxFrom = _pendingFoxFrom;
      studyPlanFoxTo = _pendingFoxTo;
    }
    _pendingFoxFrom = null;
    _pendingFoxTo = null;
    studySessionFromPlan = false;
    endQuiz();
    profileStudyPlanFocus = true;
    if (activeTab != AppTab.profile) {
      setActiveTab(AppTab.profile);
    } else {
      notifyListeners();
    }
    showToast(hop ? 'On to the next stop!' : 'Back to your study plan');
  }

  void dismissPlanSession() {
    studySessionFromPlan = false;
    _pendingFoxFrom = null;
    _pendingFoxTo = null;
  }

  void _rememberPlanSession({
    required String chapter,
    required String topic,
    required String subjectKey,
    required String subjectLabel,
    required int grade,
  }) {
    _planSessionChapter = chapter;
    _planSessionTopic = topic;
    _planSessionSubjectKey = subjectKey;
    _planSessionSubjectLabel = subjectLabel;
    _planSessionGrade = grade;
  }

  void _mergeServerStudyPlanProgress() {
    final picked = pickStudyPlanProgress(
      StudyPlanProgress.tryParse(_serverStudyPlanRaw),
      StudyPlanProgress.tryParse(wallet.studyPlanProgress),
    );
    wallet.studyPlanProgress = picked?.toJson();
  }

  /// Bind the cursor to this week's plan. A new week (Monday) starts at zero.
  void ensureStudyPlanProgress() {
    final lookup = studyPlanLookup;
    final slot = studyPlanMeta?['slot_key']?.toString() ?? lookup?.slotKey;
    if (slot == null || lookup == null) return;
    final topics = studyPlanTopics;
    final n = topics.length;
    final prev = StudyPlanProgress.tryParse(wallet.studyPlanProgress);
    if (n == 0) return;
    var index = 0;
    if (prev != null &&
        prev.slotKey == slot &&
        prev.weekIndex == lookup.weekIndex) {
      index = prev.index;
    }
    if (index > n) index = n;
    if (prev != null &&
        prev.slotKey == slot &&
        prev.weekIndex == lookup.weekIndex &&
        prev.index == index) {
      return;
    }
    unawaited(
      _writeStudyPlanProgress(
        StudyPlanProgress(
          slotKey: slot,
          weekIndex: lookup.weekIndex,
          index: index,
          updatedAt:
              prev != null &&
                  prev.slotKey == slot &&
                  prev.weekIndex == lookup.weekIndex
              ? prev.updatedAt
              : DateTime.now().millisecondsSinceEpoch,
        ),
        sync:
            prev == null ||
            prev.slotKey != slot ||
            prev.weekIndex != lookup.weekIndex,
      ),
    );
  }

  /// Jump the cursor past a finished plan topic (learn or practice).
  /// Returns the fox hop when the cursor actually moved.
  ({int fromIndex, int toIndex})? advanceStudyPlanCursor() {
    final chapter = _planSessionChapter;
    final topic = _planSessionTopic;
    if (chapter == null || topic == null) return null;
    ensureStudyPlanProgress();
    final lookup = studyPlanLookup;
    final slot = studyPlanSlotKey ?? lookup?.slotKey;
    if (lookup == null || slot == null) return null;
    final topics = studyPlanTopics;
    if (topics.isEmpty) return null;
    final progress = StudyPlanProgress.tryParse(wallet.studyPlanProgress);
    if (progress == null) return null;
    if (progress.index >= topics.length) return null;
    var matchIndex = -1;
    for (var i = 0; i < topics.length; i++) {
      if (studySessionMatchesTopic(
        grade: _planSessionGrade,
        subjectKey: _planSessionSubjectKey,
        subjectLabel: _planSessionSubjectLabel,
        chapter: chapter,
        topic: topic,
        planTopic: topics[i],
      )) {
        matchIndex = i;
        break;
      }
    }
    if (matchIndex < 0) return null;
    final nextIndex = progress.index > matchIndex + 1
        ? progress.index
        : matchIndex + 1;
    if (nextIndex <= progress.index) return null;
    final capped = nextIndex > topics.length ? topics.length : nextIndex;
    final fromIndex = progress.index;
    unawaited(
      _writeStudyPlanProgress(
        StudyPlanProgress(
          slotKey: progress.slotKey,
          weekIndex: progress.weekIndex,
          index: capped,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
        sync: true,
      ),
    );
    _pendingFoxFrom = fromIndex;
    _pendingFoxTo = capped;
    return (fromIndex: fromIndex, toIndex: capped);
  }

  Future<void> _writeStudyPlanProgress(
    StudyPlanProgress progress, {
    required bool sync,
  }) async {
    wallet.studyPlanProgress = progress.toJson();
    if (sync) {
      wallet.pendingProfileDirty = true;
      wallet.profileSyncEpoch += 1;
    }
    notifyListeners();
    await _persistWallet();
    if (sync && isAuthenticated && !demoMode) {
      unawaited(flushProfileSync(force: true, reason: 'study_plan'));
    }
  }

  Future<void> loadStudyPlan() async {
    final lookup = studyPlanLookup;
    if (lookup == null || !isAuthenticated || demoMode) return;
    final gen = ++_studyPlanLoadGen;
    studyPlanSlotKey = lookup.slotKey;
    Map<String, dynamic>? cached;
    try {
      cached = await StudyPlanCache.read(lookup.slotKey);
    } catch (e) {
      debugPrint('[VL] study plan cache read: $e');
    }
    if (gen != _studyPlanLoadGen) return;
    final cachedPlan = cached?['plan'];
    if (cachedPlan is Map && '${cached?['slot_key']}' == lookup.slotKey) {
      studyPlanDoc = Map<String, dynamic>.from(cachedPlan);
      studyPlanMeta = cached;
      studyPlanError = null;
      studyPlanLoading = false;
      ensureStudyPlanProgress();
      notifyListeners();
    } else {
      studyPlanLoading = true;
      studyPlanError = null;
      notifyListeners();
    }
    try {
      final data = await _api.fetchStudyPlan(
        grade: lookup.grade,
        stream: lookup.stream,
        period: lookup.period,
        planPeriod: lookup.planPeriod,
      );
      if (gen != _studyPlanLoadGen) return;
      final plan = data['plan'];
      if (plan is Map) {
        studyPlanDoc = Map<String, dynamic>.from(plan);
        studyPlanMeta = data;
        studyPlanSlotKey = data['slot_key']?.toString() ?? lookup.slotKey;
        studyPlanError = null;
        ensureStudyPlanProgress();
        try {
          await StudyPlanCache.write(studyPlanSlotKey!, data);
        } catch (e) {
          debugPrint('[VL] study plan cache write: $e');
        }
      }
    } on ApiException catch (e) {
      if (gen != _studyPlanLoadGen) return;
      if (e.statusCode == 404) {
        if (studyPlanDoc == null) {
          studyPlanDoc = null;
          studyPlanMeta = null;
        }
        studyPlanError = null;
      } else if (studyPlanDoc == null) {
        studyPlanError = e.message;
      }
    } catch (e) {
      if (gen != _studyPlanLoadGen) return;
      if (studyPlanDoc == null) {
        studyPlanError = 'Could not load study plan';
      }
      debugPrint('[VL] study plan load: $e');
    } finally {
      if (gen == _studyPlanLoadGen) {
        studyPlanLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> openStudyPlanTopic(StudyPlanTopic topic) async {
    final grade = topic.grade ?? userProfile.grade;
    final subjectKey = ChaptersRepository.normalizeSubjectKey(
      topic.subjectLabel,
    );
    final subjects = _chapters.subjectsForGrade(grade);
    SubjectInfo? subject;
    for (final s in subjects) {
      if (s.key == subjectKey) {
        subject = s;
        break;
      }
    }
    subject ??= SubjectInfo(
      key: subjectKey,
      fullKey: subjectKey,
      chapterCount: 0,
      subchapterCount: 0,
    );
    final unit = (topic.unit ?? topic.chapter ?? topic.displayTitle).trim();
    final sub = (topic.subchapter ?? topic.chapter ?? topic.displayTitle)
        .trim();
    final chapters = _chapters.chaptersFor(subject.key, grade);
    final chapter =
        findStudyChapterForTopic(chapters, unit, sub) ??
        ChapterUnit(
          title: unit,
          topics: [sub],
          topicNodes: [TopicNode(label: sub)],
        );
    selectedGrade = grade;
    selectedSubject = subject;
    selectedChapter = chapter;
    sheetTopic = null;
    studyView = StudyViewMode.roadmap;
    profileStudyPlanFocus = false;
    studySessionFromPlan = true;
    setActiveTab(AppTab.study);
    await startLearn(chapter: chapter.name, topic: sub, fromPlan: true);
  }

  void setProfileLibraryFocus(bool value) {
    profileLibraryFocus = value;
    notifyListeners();
  }

  void setProfileSettingsFocus(bool value) {
    profileSettingsFocus = value;
    notifyListeners();
  }

  void applyProfileMap(Map<String, dynamic> p) {
    _applyProfileMap(p);
    notifyListeners();
  }

  void startOnboarding() {
    onboardingVisible = true;
    notifyListeners();
  }

  /// Hide overlay without marking the account onboarded (returning users).
  void dismissOnboardingOverlay() {
    onboardingVisible = false;
    notifyListeners();
  }

  Future<void> finishOnboarding() async {
    onboardingVisible = false;
    await markOnboardedLocally();
    // Keep local profile out of the first-time gate even if a later refresh lags.
    userProfile = userProfile.copyWith(
      isFirstTime: false,
      profileComplete: true,
    );
    notifyListeners();
  }

  Future<void> startSprint({
    required String chapter,
    String? subchapter,
    String? hubFolder,
    bool nested = false,
  }) async {
    if (sprintLoading) return;
    if (!isAuthenticated) {
      await requestSignIn();
      return;
    }
    final subjectKey = selectedSubject?.key ?? 'biology';
    _rememberPlanSession(
      chapter: chapter,
      topic: subchapter ?? chapter,
      subjectKey: subjectKey,
      subjectLabel: SubjectMetaCatalog.of(subjectKey).label,
      grade: selectedGrade,
    );
    final topicKey = subchapter != null ? '$chapter::$subchapter' : 'sprint';

    sheetTopic = null;
    sprintLoading = true;
    loadingTopic = topicKey;
    loadingLabel = subchapter ?? chapter;
    notifyListeners();

    try {
      final subjectLabel = SubjectMetaCatalog.of(subjectKey).label;
      final questions = await _packs.loadStudyPack(
        subject: subjectKey,
        subjectLabel: subjectLabel,
        grade: selectedGrade,
        chapter: chapter,
        subchapter: subchapter,
        hubFolder: hubFolder,
        nested: nested,
        topics: selectedChapter?.topicNodes,
      );
      debugPrint('[VL] sprint hub=${hubFolder ?? '-'} nested=$nested');
      // Pack load deducts credits server-side — sync balance into the store.
      unawaited(refreshCreditsIntoStore());
      startQuiz(subjectKey, questions, QuizType.sprint);
      if (!studySessionFromPlan) {
        showToast(
          'Loaded ${questions.length} question${questions.length == 1 ? '' : 's'}',
        );
      }
    } on PackLoadException catch (e) {
      if (e.code == 402 && !isPlayTester) {
        showToast(
          e.message.isNotEmpty
              ? e.message
              : "You don't have enough credits to continue.",
          type: ToastType.error,
        );
      } else if (e.code == 429) {
        showToast(
          'Too many requests. Slow down and try again shortly.',
          type: ToastType.error,
        );
      } else if (e.code == 404) {
        showToast(
          'Question pack not found for this topic. Try another chapter.',
          type: ToastType.error,
        );
      } else {
        showToast(
          e.message.isNotEmpty
              ? e.message
              : 'Could not load questions. Try again.',
          type: ToastType.error,
        );
      }
    } catch (e) {
      showToast('Could not load questions. Try again.', type: ToastType.error);
      debugPrint('[VL] startSprint failed: $e');
    } finally {
      sprintLoading = false;
      loadingTopic = null;
      loadingLabel = '';
      notifyListeners();
    }
  }

  void startQuiz(
    String subject,
    List<VlQuestion> pool, [
    QuizType type = QuizType.sprint,
    int? sessionLength,
    String? challengeCode,
    Map<String, dynamic>? challenge,
  ]) {
    final shuffled = [...pool]..shuffle();
    final length = (sessionLength ?? shuffled.length).clamp(0, shuffled.length);
    sessionId = _uuid.v4();
    sessionAnswerLog = [];
    quizActive = true;
    quizShowSummary = false;
    quizSubjectKey = subject;
    quizQuestions = shuffled;
    quizSessionLength = length;
    quizCurrentIndex = 0;
    quizSelectedOption = null;
    quizIsLocked = false;
    quizScore = 0;
    quizCorrectCount = 0;
    quizWrongCount = 0;
    quizTotalTime = 0;
    quizType = type;
    if (type == QuizType.battle) {
      activeChallenge = challenge != null
          ? Map<String, dynamic>.from(challenge)
          : null;
      final fromChallenge =
          activeChallenge?['challenge_id']?.toString() ??
          activeChallenge?['code']?.toString();
      final code = (challengeCode ?? fromChallenge)?.trim().toUpperCase();
      activeChallengeCode = (code != null && code.isNotEmpty) ? code : null;
    } else {
      activeChallenge = null;
      activeChallengeCode = null;
    }
    notifyListeners();
  }

  void selectOption(int idx) {
    quizSelectedOption = idx;
    notifyListeners();
  }

  void lockAnswer({
    required bool isCorrect,
    required double elapsed,
    required String questionId,
    required String topic,
    required String subject,
    required int selectedIndex,
    required int correctIndex,
    bool timedOut = false,
  }) {
    final entry = SessionAnswerEntry(
      questionId: questionId,
      topic: topic,
      subject: subject,
      selectedIndex: selectedIndex,
      correctIndex: correctIndex,
      isCorrect: isCorrect,
      timeSpentSeconds: elapsed,
      timedOut: timedOut,
      timestamp: DateTime.now().toUtc(),
    );

    final existingIdx = sessionAnswerLog.indexWhere(
      (e) => e.questionId == questionId,
    );
    var scoreDelta = 0;
    var correctDelta = 0;
    var wrongDelta = 0;
    var timeDelta = elapsed;

    if (existingIdx >= 0) {
      final old = sessionAnswerLog[existingIdx];
      scoreDelta = (isCorrect ? 10 : 0) - (old.isCorrect ? 10 : 0);
      correctDelta = (isCorrect ? 1 : 0) - (old.isCorrect ? 1 : 0);
      wrongDelta = (!isCorrect ? 1 : 0) - (!old.isCorrect ? 1 : 0);
      timeDelta = elapsed - old.timeSpentSeconds;
      sessionAnswerLog = [...sessionAnswerLog]..[existingIdx] = entry;
    } else {
      scoreDelta = isCorrect ? 10 : 0;
      correctDelta = isCorrect ? 1 : 0;
      wrongDelta = !isCorrect ? 1 : 0;
      sessionAnswerLog = [...sessionAnswerLog, entry];
    }

    quizIsLocked = true;
    quizScore += scoreDelta;
    quizCorrectCount += correctDelta;
    quizWrongCount += wrongDelta;
    quizTotalTime += timeDelta;
    notifyListeners();
  }

  void goToQuestion(int index) {
    final lastIndex =
        (quizSessionLength < quizQuestions.length
            ? quizSessionLength
            : quizQuestions.length) -
        1;
    if (lastIndex < 0) return;
    final clamped = index.clamp(0, lastIndex);
    final q = quizQuestions[clamped];
    SessionAnswerEntry? entry;
    for (final e in sessionAnswerLog) {
      if (e.questionId == q.id) {
        entry = e;
        break;
      }
    }
    quizCurrentIndex = clamped;
    quizSelectedOption = entry?.selectedIndex;
    quizIsLocked = entry != null;
    notifyListeners();
  }

  void prevQuestion() {
    if (quizCurrentIndex > 0) goToQuestion(quizCurrentIndex - 1);
  }

  void nextQuestion() {
    final lastIndex =
        (quizSessionLength < quizQuestions.length
            ? quizSessionLength
            : quizQuestions.length) -
        1;
    if (quizCurrentIndex < lastIndex) {
      goToQuestion(quizCurrentIndex + 1);
    } else {
      finishStudySession();
    }
  }

  Future<void> finishStudySession() async {
    quizShowSummary = true;
    quizActive = false;
    if (quizType == QuizType.sprint) {
      advanceStudyPlanCursor();
    }
    final sprintSession = quizType != QuizType.battle;
    userProfile = userProfile.copyWith(
      xp: userProfile.xp + quizScore,
      sprints: userProfile.sprints + (sprintSession ? 1 : 0),
    );
    notifyListeners();

    // Battle: client-grade → POST /api/challenge/submit (TMA challengeBuffer).
    if (quizType == QuizType.battle &&
        (activeChallengeCode ?? '').isNotEmpty &&
        isAuthenticated) {
      unawaited(_submitChallengeScore());
    }

    final payload = <String, dynamic>{
      'sessionId': sessionId ?? _uuid.v4(),
      'sessionType': quizType == QuizType.battle ? 'challenge' : 'sprint',
      'subject': quizSubjectKey ?? selectedSubject?.key ?? 'general',
      'grade': selectedGrade,
      'xpEarned': quizScore,
      'correctCount': quizCorrectCount,
      'wrongCount': quizWrongCount,
      'totalTime': quizTotalTime,
      'questions': sessionAnswerLog.map((e) => e.toJson()).toList(),
      if ((activeChallengeCode ?? '').isNotEmpty)
        'challengeId': activeChallengeCode,
    };

    await recordSessionDelta(
      xpEarned: quizScore,
      sprintsDelta: sprintSession ? 1 : 0,
      correctCount: quizCorrectCount,
      wrongCount: quizWrongCount,
      sessionType: quizType == QuizType.battle ? 'challenge' : 'sprint',
    );

    if (!isAuthenticated) {
      await _pendingQueue.enqueue(payload, uid: 'demo');
      return;
    }

    try {
      // Read-only on the Worker (`deferredUserWrite`). XP stays in the phone bag.
      await _api.completeSession(payload);
      await _flushPendingSessions();
    } on ApiException catch (e) {
      debugPrint('[VL] session sync failed: $e');
      if (e.statusCode == 401) {
        // handleSessionExpired already fired from ApiClient — do not queue.
        return;
      }
      await _pendingQueue.enqueue(payload, uid: userUid);
    } catch (e) {
      debugPrint('[VL] session sync failed: $e');
      await _pendingQueue.enqueue(payload, uid: userUid);
    }
  }

  Future<void> _submitChallengeScore() async {
    final code = activeChallengeCode;
    if (code == null || code.isEmpty) return;
    final total = quizSessionLength > 0
        ? quizSessionLength
        : (quizQuestions.isNotEmpty
              ? quizQuestions.length
              : sessionAnswerLog.length.clamp(1, 999));
    final correct = quizCorrectCount;
    final scorePercent = total > 0 ? ((correct / total) * 100).round() : 0;
    try {
      await _api.submitChallenge(
        challengeId: code,
        correct: correct,
        total: total,
        scorePercent: scorePercent,
        timeTakenSeconds: quizTotalTime.round(),
        avatar: userProfile.avatar,
      );
      debugPrint('[VL] challenge submit ok $code score=$scorePercent');
    } catch (e) {
      debugPrint('[VL] challenge submit failed: $e');
      showToast('Could not submit battle score', type: ToastType.error);
    }
  }

  /// Apply local XP / battlesWon from H2H finalize (TMA profileDelta).
  void applyLocalProfileDelta({int xpDelta = 0, int battlesWonDelta = 0}) {
    if (xpDelta == 0 && battlesWonDelta == 0) return;
    userProfile = userProfile.copyWith(
      xp: userProfile.xp + xpDelta,
      battlesWon: userProfile.battlesWon + battlesWonDelta,
    );
    notifyListeners();
  }

  /// Returns `true` when there was nothing to flush or flush succeeded.
  Future<bool> _flushPendingSessions({bool silent = false}) async {
    final uid = userUid;
    if (!isAuthenticated || uid == null || uid.isEmpty) return true;
    await _pendingQueue.dropUnstamped();
    final pending = await _pendingQueue.loadForUid(uid);
    if (pending.isEmpty) return true;
    try {
      final cleaned = pending.map((e) {
        final m = Map<String, dynamic>.from(e)..remove('_uid');
        return m;
      }).toList();
      await _api.completeSessionBatch(cleaned);
      await _pendingQueue.removeForUid(uid);
      if (!silent) {
        showToast(
          'Synced ${pending.length} offline session${pending.length == 1 ? '' : 's'}',
        );
      }
      return true;
    } catch (e) {
      debugPrint('[VL] pending flush failed: $e');
      if (!silent) {
        showToast('Could not sync offline sessions', type: ToastType.error);
      }
      return false;
    }
  }

  /// Public wrapper for Profile “Sync with Server”.
  Future<bool> flushPendingSessionsPublic({bool silent = false}) =>
      _flushPendingSessions(silent: silent);

  void endQuiz() {
    quizActive = false;
    quizShowSummary = false;
    activeChallengeCode = null;
    activeChallenge = null;
    notifyListeners();
  }

  void setExamLoading({required bool loading, String label = ''}) {
    examLoading = loading;
    examLoadingLabel = label;
    notifyListeners();
  }

  void startExam(
    String subject,
    List<VlQuestion> pool,
    int timeLimitSeconds, {
    String mode = 'mock',
  }) {
    final shuffled = [...pool]..shuffle();
    sessionId = _uuid.v4();
    sessionAnswerLog = [];
    examActive = true;
    examShowReview = false;
    examMode = mode == 'practice' ? 'practice' : 'mock';
    examSubject = subject;
    examQuestions = shuffled;
    examCurrentIndex = 0;
    examAnswers = {};
    examTimeLimit = timeLimitSeconds;
    examTimeLeft = timeLimitSeconds;
    notifyListeners();
  }

  void setExamAnswer(int qIdx, int optIdx) {
    if (examAnswers.containsKey(qIdx)) return;
    examAnswers = {...examAnswers, qIdx: optIdx};
    notifyListeners();
  }

  void setExamIndex(int idx) {
    if (examQuestions.isEmpty) return;
    examCurrentIndex = idx.clamp(0, examQuestions.length - 1);
    notifyListeners();
  }

  void tickExamTimer() {
    if (!examActive || examTimeLeft <= 0) return;
    examTimeLeft -= 1;
    if (examTimeLeft <= 0) {
      finishExam();
      return;
    }
    notifyListeners();
  }

  void finishExam() {
    examActive = false;
    examShowReview = true;
    notifyListeners();
    // Fire-and-forget XP sync (same checkpoint as TMA exam review).
    unawaited(_syncExamSession());
  }

  /// TMA Exit — leave exam without review / XP sync.
  void abandonExam() {
    examActive = false;
    examShowReview = false;
    examMode = 'mock';
    examQuestions = [];
    examAnswers = {};
    examCurrentIndex = 0;
    notifyListeners();
  }

  Future<void> _syncExamSession() async {
    final questions = <Map<String, dynamic>>[];
    for (var i = 0; i < examQuestions.length; i++) {
      final q = examQuestions[i];
      final selected = examAnswers[i];
      final correct = q.correctAnswerIndex;
      final isCorrect = selected != null && selected == correct;
      questions.add({
        'questionId': q.id,
        'topic': q.topic,
        'subject': q.subject,
        'selectedIndex': selected ?? -1,
        'correctIndex': correct,
        'isCorrect': isCorrect,
        'timeSpentSeconds': 0,
        'timedOut': false,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      });
    }
    final correctCount = questions.where((q) => q['isCorrect'] == true).length;
    final wrongCount = questions.length - correctCount;
    final xpEarned = correctCount * 10;
    final totalTime = (examTimeLimit - examTimeLeft).clamp(0, examTimeLimit);

    userProfile = userProfile.copyWith(xp: userProfile.xp + xpEarned);
    notifyListeners();
    await recordSessionDelta(
      xpEarned: xpEarned,
      correctCount: correctCount,
      wrongCount: wrongCount,
      sessionType: 'exam',
    );

    final payload = <String, dynamic>{
      'sessionId': sessionId ?? _uuid.v4(),
      'sessionType': 'exam',
      'subject': examSubject ?? 'exam',
      'grade': selectedGrade,
      'xpEarned': xpEarned,
      'correctCount': correctCount,
      'wrongCount': wrongCount,
      'totalTime': totalTime,
      'questions': questions,
    };

    if (!isAuthenticated) {
      await _pendingQueue.enqueue(payload, uid: 'demo');
      return;
    }

    try {
      await _api.completeSession(payload);
    } on ApiException catch (e) {
      debugPrint('[VL] exam session sync failed: $e');
      if (e.statusCode == 401) return;
      await _pendingQueue.enqueue(payload, uid: userUid);
    } catch (e) {
      debugPrint('[VL] exam session sync failed: $e');
      await _pendingQueue.enqueue(payload, uid: userUid);
    }
  }

  void closeExamReview() {
    examShowReview = false;
    examMode = 'mock';
    notifyListeners();
  }

  int get examCorrectCount {
    var n = 0;
    for (final entry in examAnswers.entries) {
      final q = examQuestions[entry.key];
      if (entry.value == q.correctAnswerIndex) n++;
    }
    return n;
  }

  void addToVault(VlQuestion question) {
    if (vault.any((q) => q.id == question.id)) return;
    vault = [...vault, question];
    if (vault.length > 50) {
      vault = vault.sublist(vault.length - 50);
    }
    notifyListeners();
  }

  void removeFromVault(String id) {
    vault = vault.where((q) => q.id != id).toList();
    notifyListeners();
  }

  void clearVault() {
    vault = [];
    notifyListeners();
  }

  void addSavedQuestion(VlQuestion question) {
    if (savedQuestions.any((q) => q.id == question.id)) return;
    savedQuestions = [...savedQuestions, question];
    if (savedQuestions.length > 50) {
      savedQuestions = savedQuestions.sublist(savedQuestions.length - 50);
    }
    notifyListeners();
  }

  void removeSavedQuestion(String id) {
    savedQuestions = savedQuestions.where((q) => q.id != id).toList();
    notifyListeners();
  }

  void clearSavedQuestions() {
    savedQuestions = [];
    notifyListeners();
  }

  bool isQuestionSaved(String id) => savedQuestions.any((q) => q.id == id);

  void setUserProfile(UserProfile Function(UserProfile) updater) {
    userProfile = updater(userProfile);
    notifyListeners();
  }

  void showToast(String message, {ToastType type = ToastType.success}) {
    final id = DateTime.now().millisecondsSinceEpoch;
    toast = ToastMessage(id: id, message: message, type: type);
    notifyListeners();
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (toast?.id == id) {
        toast = null;
        notifyListeners();
      }
    });
  }

  void dismissToast() {
    toast = null;
    notifyListeners();
  }

  bool get hideBottomNav =>
      quizActive || examActive || quizShowSummary || learnSession != null;

  bool get hideHeader => quizActive || examActive || quizShowSummary;

  /// Ignore unused config lint when demo flag referenced from UI only.
  static bool get demoPacksEnabled => ApiConfig.allowDemoPacks;
}
