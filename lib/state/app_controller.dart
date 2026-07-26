import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/config/api_config.dart';
import '../data/api_client.dart';
import '../data/chapters_repository.dart';
import '../data/question_pack_service.dart';
import '../data/session_pending_queue.dart';
import '../data/session_storage.dart';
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
  ref.watch(apiClientProvider).onSessionExpired = controller.handleSessionExpired;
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
  ]) : _pendingQueue = pendingQueue ?? SessionPendingQueue();

  final ChaptersRepository _chapters;
  final QuestionPackService _packs;
  final SessionStorage _sessionStorage;
  final ApiClient _api;
  final SessionPendingQueue _pendingQueue;
  final _uuid = const Uuid();

  bool bootstrapped = false;
  bool demoMode = false;
  String? sessionKickMessage;

  AppTab activeTab = AppTab.study;
  int selectedGrade = 12;
  SubjectInfo? selectedSubject;
  StudyViewMode studyView = StudyViewMode.subjects;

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

  bool sprintLoading = false;
  String? loadingTopic;
  String loadingLabel = '';

  String? authToken;
  String? userUid;
  String? activeSessionId;

  UserProfile userProfile = const UserProfile(name: 'Student', streak: 1);
  List<VlQuestion> vault = [];
  List<VlQuestion> savedQuestions = [];
  bool profileLibraryFocus = false;
  bool profileSettingsFocus = false;
  bool onboardingVisible = false;

  ToastMessage? toast;
  bool chaptersReady = false;
  String? chaptersError;

  bool get isAuthenticated =>
      authToken != null && authToken!.isNotEmpty && !demoMode;

  bool get canEnterApp => isAuthenticated || demoMode;

  Future<void> bootstrap() async {
    try {
      final token = await _sessionStorage.readToken();
      final uid = await _sessionStorage.readUid();
      final sid = await _sessionStorage.readSessionId();
      if (token != null && token.isNotEmpty) {
        await _applyAuth(token: token, uid: uid, sessionId: sid);
        try {
          final data = await _api.fetchProfile();
          final profile = data['profile'];
          if (profile is Map) {
            _applyProfileMap(Map<String, dynamic>.from(profile));
          }
        } on ApiException catch (e) {
          if (e.isSessionSuperseded || e.statusCode == 401) {
            await handleSessionExpired(
              e.isSessionSuperseded
                  ? 'Your account was logged in from another device.'
                  : 'Session expired. Sign in again.',
            );
          }
        } catch (e) {
          debugPrint('[VL] profile refresh: $e');
        }
      }

      await _chapters.load();
      final grades = _chapters.grades();
      if (grades.isNotEmpty && !grades.contains(selectedGrade)) {
        selectedGrade = grades.contains(12) ? 12 : grades.last;
      }
      chaptersReady = true;
      chaptersError = null;
      if (isAuthenticated) {
        await _flushPendingSessions();
      }
    } catch (e) {
      chaptersError = e.toString();
      chaptersReady = false;
    }
    bootstrapped = true;
    notifyListeners();
  }

  Future<void> _applyAuth({
    required String token,
    String? uid,
    String? sessionId,
  }) async {
    authToken = token;
    userUid = uid;
    activeSessionId = sessionId;
    demoMode = false;
    _packs.authToken = token;
    _api.authToken = token;
  }

  void _applyProfileMap(Map<String, dynamic> p) {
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
      notificationsEnabled: p['notificationsEnabled'] == true,
      isFirstTime: p['isFirstTime'] == true || p['is_first_time'] == true,
      profileComplete: p['profileComplete'] == true,
      creditsBalance: int.tryParse(
            '${p['credits_balance'] ?? (p['credits'] is Map ? (p['credits'] as Map)['balance'] : 0) ?? 0}',
          ) ??
          0,
      tierLevel: (p['tier_level'] ?? 'free').toString(),
    );
    selectedGrade = userProfile.grade;
  }

  void applyProfileFromApi(Map<String, dynamic> profile) {
    _applyProfileMap(profile);
    notifyListeners();
  }

  Future<void> acceptAuthResponse(Map<String, dynamic> data) async {
    final token = data['token']?.toString();
    if (token == null || token.isEmpty) {
      throw ApiException('No token in auth response');
    }
    final profile = data['profile'];
    final uid = profile is Map
        ? (profile['uid'] ?? data['uid'])?.toString()
        : data['uid']?.toString();
    final sid = (data['session_id'] ?? data['sessionId'])?.toString();

    await _sessionStorage.saveSession(
      token: token,
      uid: uid,
      sessionId: sid,
    );
    await _applyAuth(token: token, uid: uid, sessionId: sid);
    if (profile is Map) {
      _applyProfileMap(Map<String, dynamic>.from(profile));
    }
    sessionKickMessage = null;
    notifyListeners();
  }

  Future<void> handleSessionExpired(String message) async {
    await _sessionStorage.clear();
    authToken = null;
    userUid = null;
    activeSessionId = null;
    demoMode = false;
    _packs.authToken = null;
    _api.authToken = null;
    sessionKickMessage = message;
    notifyListeners();
  }

  void enterDemoMode() {
    demoMode = true;
    sessionKickMessage = null;
    userProfile = userProfile.copyWith(name: 'Demo Student');
    notifyListeners();
  }

  Future<void> signOut() async {
    await _sessionStorage.clear();
    authToken = null;
    userUid = null;
    activeSessionId = null;
    demoMode = false;
    _packs.authToken = null;
    _api.authToken = null;
    notifyListeners();
  }

  List<int> get grades => _chapters.grades();

  List<SubjectInfo> subjectsForSelectedGrade() =>
      _chapters.subjectsForGrade(selectedGrade);

  List<ChapterUnit> chaptersForSelectedSubject() {
    final subject = selectedSubject;
    if (subject == null) return const [];
    return _chapters.chaptersFor(subject.key, selectedGrade);
  }

  List<ChapterUnit> chaptersFor(String subjectKey, int grade) =>
      _chapters.chaptersFor(subjectKey, grade);

  List<SubjectInfo> subjectsForGrade(int grade) =>
      _chapters.subjectsForGrade(grade);

  void setActiveTab(AppTab tab) {
    if (activeTab == tab) return;
    activeTab = tab;
    notifyListeners();
  }

  void setSelectedGrade(int grade) {
    selectedGrade = grade;
    selectedSubject = null;
    studyView = StudyViewMode.subjects;
    userProfile = userProfile.copyWith(grade: grade);
    notifyListeners();
  }

  void openSubject(SubjectInfo subject) {
    selectedSubject = subject;
    studyView = StudyViewMode.chapters;
    notifyListeners();
  }

  void backToSubjects() {
    selectedSubject = null;
    studyView = StudyViewMode.subjects;
    notifyListeners();
  }

  void setAuthToken(String? token) {
    authToken = token;
    _packs.authToken = token;
    _api.authToken = token;
    notifyListeners();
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

  void finishOnboarding() {
    onboardingVisible = false;
    notifyListeners();
  }

  Future<void> startSprint({
    required String chapter,
    String? subchapter,
  }) async {
    if (sprintLoading) return;
    final subjectKey = selectedSubject?.key ?? 'biology';
    final topicKey =
        subchapter != null ? '$chapter::$subchapter' : 'sprint';

    sprintLoading = true;
    loadingTopic = topicKey;
    loadingLabel = subchapter ?? chapter;
    notifyListeners();

    try {
      final questions = await _packs.loadStudyPack(
        subject: subjectKey,
        grade: selectedGrade,
        chapter: chapter,
        subchapter: subchapter,
      );
      startQuiz(subjectKey, questions, QuizType.sprint);
      showToast(
        'Loaded ${questions.length} question${questions.length == 1 ? '' : 's'}',
      );
    } on PackLoadException catch (e) {
      if (e.code == 402) {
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

    final existingIdx =
        sessionAnswerLog.indexWhere((e) => e.questionId == questionId);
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
    userProfile = userProfile.copyWith(
      xp: userProfile.xp + quizScore,
      sprints: userProfile.sprints + 1,
    );
    notifyListeners();

    final payload = <String, dynamic>{
      'sessionId': sessionId ?? _uuid.v4(),
      'sessionType': 'sprint',
      'subject': quizSubjectKey ?? selectedSubject?.key ?? 'general',
      'grade': selectedGrade,
      'xpEarned': quizScore,
      'correctCount': quizCorrectCount,
      'wrongCount': quizWrongCount,
      'totalTime': quizTotalTime,
      'questions': sessionAnswerLog.map((e) => e.toJson()).toList(),
    };

    if (!isAuthenticated) {
      await _pendingQueue.enqueue(payload);
      return;
    }

    try {
      final result = await _api.completeSession(payload);
      if (result['xp'] != null) {
        userProfile = userProfile.copyWith(
          xp: int.tryParse('${result['xp']}') ?? userProfile.xp,
          accuracy:
              int.tryParse('${result['accuracy']}') ?? userProfile.accuracy,
          streak: int.tryParse('${result['streak']}') ?? userProfile.streak,
        );
        notifyListeners();
      }
      await _flushPendingSessions();
    } on ApiException catch (e) {
      debugPrint('[VL] session sync failed: $e');
      await _pendingQueue.enqueue(payload);
      if (e.isSessionSuperseded) {
        await handleSessionExpired(
          'Your account was logged in from another device.',
        );
      }
    } catch (e) {
      debugPrint('[VL] session sync failed: $e');
      await _pendingQueue.enqueue(payload);
    }
  }

  Future<void> _flushPendingSessions() async {
    if (!isAuthenticated) return;
    final pending = await _pendingQueue.load();
    if (pending.isEmpty) return;
    try {
      await _api.completeSessionBatch(pending);
      await _pendingQueue.clear();
      showToast(
        'Synced ${pending.length} offline session${pending.length == 1 ? '' : 's'}',
      );
    } catch (e) {
      debugPrint('[VL] pending flush failed: $e');
    }
  }

  void endQuiz() {
    quizActive = false;
    quizShowSummary = false;
    notifyListeners();
  }

  void setExamLoading({required bool loading, String label = ''}) {
    examLoading = loading;
    examLoadingLabel = label;
    notifyListeners();
  }

  void startExam(String subject, List<VlQuestion> pool, int timeLimitSeconds) {
    final shuffled = [...pool]..shuffle();
    sessionId = _uuid.v4();
    sessionAnswerLog = [];
    examActive = true;
    examShowReview = false;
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
  }

  void closeExamReview() {
    examShowReview = false;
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
      quizActive || examActive || quizShowSummary || examShowReview;

  bool get hideHeader =>
      quizActive || examActive || quizShowSummary || examShowReview;

  /// Ignore unused config lint when demo flag referenced from UI only.
  static bool get demoPacksEnabled => ApiConfig.allowDemoPacks;
}
