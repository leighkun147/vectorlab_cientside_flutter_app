/// Mirrors TMA `questionCdn.js` + D1 challenge/H2H question fetch.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../models/question.dart';
import '../models/study_models.dart';
import 'academic/academic_keys.dart';
import 'academic/academic_pack_client.dart';

class PackLoadException implements Exception {
  PackLoadException(this.message, {this.code});
  final String message;
  final int? code;

  @override
  String toString() => message;
}

class QuestionPackService {
  QuestionPackService({http.Client? client, AcademicPackClient? packs})
      : _client = client ?? http.Client(),
        _packs = packs ?? academicPackClient;

  final http.Client _client;
  final AcademicPackClient _packs;
  String? authToken;
  bool waiveCredits = false;

  void syncAuth(String? token) {
    authToken = token;
    _packs.authToken = token;
  }

  void setWaiveCredits(bool value) {
    waiveCredits = value;
    _packs.waiveCredits = value;
  }

  void clearCaches() {
    // Exact-key fetches are not unit-cached (TMA parity).
  }

  // ── Study (exact MCQ r2Key, 1 Class B) ────────────────────────────────

  Future<List<VlQuestion>> loadStudyPack({
    required String subject,
    String? subjectLabel,
    required int grade,
    required String chapter,
    String? subchapter,
    String? hubFolder,
    bool nested = false,
    List<TopicNode>? topics,
  }) async {
    final topic = (subchapter != null && subchapter.trim().isNotEmpty)
        ? subchapter.trim()
        : chapter.trim();
    if (chapter.trim().isEmpty || topic.isEmpty) {
      throw PackLoadException(
        'Study requires a chapter and topic',
        code: 404,
      );
    }

    try {
      final r2Key = buildMcqKey(
        grade: grade,
        subjectKey: subject,
        subjectLabel: subjectLabel,
        unit: chapter,
        topic: topic,
        hubFolder: hubFolder,
        nested: nested,
        topics: topics,
      );
      _packs.authToken = authToken;
      final raw = await _packs.fetchPack(
        packType: 'study',
        r2Key: r2Key,
        body: {
          'gradeLabel': gradeFolder(grade),
          'subjectLabel': subjectFolder(subject, subjectLabel),
          'unit': chapter,
          'topic': topic,
        },
        creditIntent: PackCreditEstimates.study,
      );
      final questions = _questionsFromBody(
        raw,
        subjectKey: subject,
        gradeHint: grade,
      );
      if (questions.isEmpty) {
        throw PackLoadException(
          'Question pack not found for $topic',
          code: 404,
        );
      }
      debugPrint('[VL] study pack $r2Key → ${questions.length} Qs');
      return [
        for (final q in questions)
          VlQuestion(
            id: q.id,
            question: q.question,
            options: q.options,
            correctAnswerIndex: q.correctAnswerIndex,
            explanation: q.explanation,
            subject: q.subject.isEmpty ? subject : q.subject,
            grade: q.grade ?? grade,
            chapter: chapter,
            subChapter: subchapter ?? q.subChapter,
            difficultyLevel: q.difficultyLevel,
            blockId: q.blockId,
          ),
      ];
    } on PackLoadException catch (e) {
      if (authToken == null || authToken!.isEmpty) {
        if (ApiConfig.allowDemoPacks &&
            (e.code == 401 || e.code == 403 || e.code == 503)) {
          return _loadDemoPack(
            subject: subject,
            chapter: chapter,
            subchapter: subchapter,
          );
        }
      }
      rethrow;
    } catch (e) {
      if (e is PackLoadException) rethrow;
      if ((authToken == null || authToken!.isEmpty) && ApiConfig.allowDemoPacks) {
        return _loadDemoPack(
          subject: subject,
          chapter: chapter,
          subchapter: subchapter,
        );
      }
      rethrow;
    }
  }

  // ── Model exams (exact model_exams/{folder}/{file}) ───────────────────

  Future<List<VlQuestion>> loadExamBundle(
    String bundleId, {
    String? folder,
    String? filename,
  }) async {
    final subjectFolderName = (folder ?? '').trim();
    final file = (filename != null && filename.trim().isNotEmpty)
        ? filename.trim()
        : (bundleId.endsWith('.json') ? bundleId : '$bundleId.json');

    if (subjectFolderName.isEmpty) {
      throw PackLoadException(
        'Exam pack not found: missing folder for $bundleId',
        code: 404,
      );
    }

    try {
      final r2Key = buildExamKey(folder: subjectFolderName, filename: file);
      _packs.authToken = authToken;
      final raw = await _packs.fetchPack(
        packType: 'exam',
        r2Key: r2Key,
        body: {
          'folder': subjectFolderName,
          'filename': file.endsWith('.json') ? file : '$file.json',
        },
        creditIntent: PackCreditEstimates.exam,
      );
      final questions = _questionsFromBody(
        raw,
        subjectKey: _normalizeSubjectKey(subjectFolderName),
      );
      if (questions.isEmpty) {
        throw PackLoadException('Exam pack not found: $r2Key', code: 404);
      }
      debugPrint('[VL] exam pack $r2Key → ${questions.length} Qs');
      return questions;
    } on PackLoadException catch (e) {
      if (e.code == 402 || e.code == 403 || e.code == 429) rethrow;
      if ((authToken == null || authToken!.isEmpty) && ApiConfig.allowDemoPacks) {
        debugPrint('[VL] exam demo fallback for $bundleId (unsigned)');
        return _loadDemoPack(subject: 'general', chapter: bundleId);
      }
      rethrow;
    } catch (e) {
      if (e is PackLoadException) rethrow;
      if ((authToken == null || authToken!.isEmpty) && ApiConfig.allowDemoPacks) {
        return _loadDemoPack(subject: 'general', chapter: bundleId);
      }
      rethrow;
    }
  }

  // ── Past-year EUEE (separate R2 prefix) ───────────────────────────────

  Future<List<VlQuestion>> loadPastYearExam({
    required String r2Prefix,
    required String filename,
    String title = '',
  }) async {
    final file =
        filename.endsWith('.json') ? filename : '$filename.json';
    final prefix = r2Prefix.replaceAll(RegExp(r'/$'), '');
    final r2Key = '$prefix/$file';
    _packs.authToken = authToken;
    final raw = await _packs.fetchPack(
      packType: 'past_exam',
      r2Key: r2Key,
      creditIntent: PackCreditEstimates.pastExam,
    );
    final questions = _questionsFromBody(
      raw,
      subjectKey: _normalizeSubjectKey(prefix.split('/').last),
    );
    if (questions.isEmpty) {
      throw PackLoadException('Past year exam not found: $r2Key', code: 404);
    }
    debugPrint('[VL] past_exam $r2Key → ${questions.length} Qs ($title)');
    return questions;
  }

  // ── Challenge / H2H via API Worker D1 ─────────────────────────────────

  Future<List<VlQuestion>> loadChallengePack(
    String challengeId, {
    String subjectKey = 'biology',
    int? gradeHint,
  }) async {
    final cid = challengeId.trim().toUpperCase();
    try {
      final body = await _postApiJson(
        '/api/challenge/questions',
        {
          'challenge_id': cid,
          'credit_intent': PackCreditEstimates.challenge,
          'initData': '',
        },
        creditIntent: PackCreditEstimates.challenge,
      );
      final questions = _questionsFromBody(
        body,
        subjectKey: subjectKey,
        gradeHint: gradeHint,
      );
      if (questions.isEmpty) {
        throw PackLoadException('Challenge pack empty', code: 404);
      }
      return questions;
    } on PackLoadException catch (e) {
      if ((authToken == null || authToken!.isEmpty) &&
          ApiConfig.allowDemoPacks &&
          (e.code == 401 || e.code == 403 || e.code == 503)) {
        return _loadDemoPack(subject: subjectKey, chapter: challengeId);
      }
      rethrow;
    }
  }

  Future<List<VlQuestion>> loadH2hQuestionsByIds(
    List<String> questionIds, {
    String subjectKey = 'biology',
    int? gradeHint,
  }) async {
    final ids = [
      for (final id in questionIds)
        if (id.trim().isNotEmpty) id.trim(),
    ];
    if (ids.isEmpty) {
      throw PackLoadException('No question ids to fetch', code: 404);
    }
    try {
      final body = await _postApiJson(
        '/api/h2h/questions-by-ids',
        {
          'questionIds': ids,
          'credit_intent': PackCreditEstimates.h2h,
          'initData': '',
        },
        creditIntent: PackCreditEstimates.h2h,
      );
      final questions = _questionsFromBody(
        body,
        subjectKey: subjectKey,
        gradeHint: gradeHint,
      );
      if (questions.isEmpty) {
        throw PackLoadException('H2H pack empty', code: 404);
      }
      return questions;
    } on PackLoadException catch (e) {
      if ((authToken == null || authToken!.isEmpty) &&
          ApiConfig.allowDemoPacks &&
          (e.code == 401 ||
              e.code == 403 ||
              e.code == 503 ||
              e.code == 402)) {
        return _loadDemoPack(subject: subjectKey, chapter: ids.first);
      }
      rethrow;
    }
  }

  /// @deprecated Prefer [loadH2hQuestionsByIds] (TMA parity).
  Future<List<VlQuestion>> loadH2hPack(String matchId) async {
    throw PackLoadException(
      'H2H must load by question ids (match $matchId)',
      code: 400,
    );
  }

  // ── Shared helpers ────────────────────────────────────────────────────

  static bool matchesTopic(String? text, String? needle) {
    final a = (text ?? '').toLowerCase().trim();
    final b = (needle ?? '').toLowerCase().trim();
    if (a.isEmpty || b.isEmpty) return false;
    return a.contains(b) || b.contains(a);
  }

  List<VlQuestion> _filterByCurriculum(
    List<VlQuestion> pool, {
    required String subject,
    required int grade,
    String? chapter,
    String? subchapter,
  }) {
    final normalized = [
      for (final q in pool)
        VlQuestion(
          id: q.id,
          question: q.question,
          options: q.options,
          correctAnswerIndex: q.correctAnswerIndex,
          explanation: q.explanation,
          subject: q.subject.isEmpty ? subject : q.subject,
          grade: q.grade ?? grade,
          chapter: q.chapter,
          subChapter: q.subChapter,
          difficultyLevel: q.difficultyLevel,
          blockId: q.blockId,
        ),
    ];

    if (subchapter != null && subchapter.trim().isNotEmpty) {
      final bySub = normalized
          .where((q) => matchesTopic(q.subChapter, subchapter))
          .toList();
      if (bySub.isNotEmpty) return bySub;
    }
    if (chapter != null && chapter.trim().isNotEmpty) {
      final byChapter = normalized
          .where((q) => matchesTopic(q.chapter, chapter))
          .toList();
      if (byChapter.isNotEmpty) return byChapter;
    }
    return normalized;
  }

  static String _normalizeSubjectKey(String raw) {
    final subj = raw.toLowerCase();
    if (subj.contains('bio')) return 'biology';
    if (subj.contains('chem')) return 'chemistry';
    if (subj.contains('phys')) return 'physics';
    if (subj.contains('math')) return 'mathematics';
    if (subj.contains('econ')) return 'economics';
    if (subj.contains('hist')) return 'history';
    if (subj.contains('geo')) return 'geography';
    if (subj.contains('eng') || subj.contains('sat')) return 'english_sat';
    return subj.isEmpty ? 'general' : subj;
  }

  List<VlQuestion> _questionsFromBody(
    Map<String, dynamic> body, {
    required String subjectKey,
    int? gradeHint,
  }) {
    final raw = body['questions'];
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
        .toList();
  }

  Future<Map<String, dynamic>> _postApiJson(
    String path,
    Map<String, dynamic> payload, {
    int? creditIntent,
  }) async {
    final base = ApiConfig.apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse('$base$path');
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    final intent = waiveCredits ? 0 : creditIntent;
    if (waiveCredits) payload['credit_intent'] = 0;
    if (intent != null && intent > 0) {
      headers['X-Credit-Intent'] = '$intent';
    }

    debugPrint(
      '[VL] api POST $path auth=${token != null && token.isNotEmpty}',
    );

    final res = await _client.post(
      uri,
      headers: headers,
      body: jsonEncode(payload),
    );

    Map<String, dynamic> body = {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) body = Map<String, dynamic>.from(decoded);
    } catch (_) {}

    if (res.statusCode == 402 ||
        res.statusCode == 403 ||
        res.statusCode == 429 ||
        res.statusCode == 401 ||
        res.statusCode == 404) {
      throw PackLoadException(
        (body['error'] ?? body['message'] ?? 'API request failed')
            .toString(),
        code: res.statusCode,
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw PackLoadException(
        (body['error'] ?? 'API request failed (${res.statusCode})').toString(),
        code: res.statusCode,
      );
    }
    final charged = body['credit'] is Map ? body['credit']['deducted'] : null;
    if (charged != null) body['__creditCost'] = charged;
    return body;
  }

  Future<List<VlQuestion>> _loadDemoPack({
    required String subject,
    required String chapter,
    String? subchapter,
  }) async {
    final raw = await rootBundle.loadString('assets/data/demo_questions.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final list = (data['questions'] as List)
        .whereType<Map>()
        .map(
          (e) => VlQuestion.fromJson(
            Map<String, dynamic>.from(e),
            subjectKey: subject,
          ),
        )
        .toList();

    final bySubject = list.where((q) => q.subject == subject).toList();
    final pool = bySubject.isNotEmpty ? bySubject : list;
    final filtered = _filterByCurriculum(
      pool,
      subject: subject,
      grade: 12,
      chapter: chapter,
      subchapter: subchapter,
    );
    return filtered
        .map(
          (q) => VlQuestion(
            id: q.id,
            question: q.question,
            options: q.options,
            correctAnswerIndex: q.correctAnswerIndex,
            explanation: q.explanation,
            subject: subject,
            grade: q.grade,
            chapter: chapter,
            subChapter: subchapter ?? q.subChapter,
            difficultyLevel: q.difficultyLevel,
            blockId: q.blockId,
          ),
        )
        .toList();
  }
}
