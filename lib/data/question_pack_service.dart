import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../models/question.dart';

class PackLoadException implements Exception {
  PackLoadException(this.message, {this.code});
  final String message;
  final int? code;

  @override
  String toString() => message;
}

/// Mirrors TMA `questionCdn.js` + `workerBundle.js`.
class QuestionPackService {
  QuestionPackService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String? authToken;

  Future<List<VlQuestion>> loadStudyPack({
    required String subject,
    required int grade,
    required String chapter,
    String? subchapter,
  }) async {
    final gradeKey = '${subject}_${grade.toString().padLeft(2, '0')}';

    try {
      final questions = await _postWorkerList('/api/get-pack', {
        'packType': 'study',
        'gradeKey': gradeKey,
        'unit': chapter,
        'initData': '',
      });
      final filtered =
          _filterBySubchapter(questions, subject, grade, subchapter);
      if (filtered.isEmpty) {
        throw PackLoadException(
          'Question pack not found for this topic. Try another chapter.',
          code: 404,
        );
      }
      return filtered;
    } on PackLoadException catch (e) {
      if (ApiConfig.allowDemoPacks &&
          (e.code == 401 || e.code == 403 || e.code == 503)) {
        return _loadDemoPack(
            subject: subject, chapter: chapter, subchapter: subchapter);
      }
      rethrow;
    } catch (_) {
      if (ApiConfig.allowDemoPacks) {
        return _loadDemoPack(
            subject: subject, chapter: chapter, subchapter: subchapter);
      }
      rethrow;
    }
  }

  Future<List<VlQuestion>> loadExamBundle(String bundleId,
      {String? folder}) async {
    try {
      final questions = await _postWorkerList('/api/get-bundle', {
        'bundleId': bundleId,
        if (folder != null && folder.isNotEmpty) 'r2_path': folder,
        'initData': '',
      });
      if (questions.isEmpty) {
        throw PackLoadException('Exam pack empty', code: 404);
      }
      return questions;
    } on PackLoadException catch (e) {
      if (ApiConfig.allowDemoPacks &&
          (e.code == 401 ||
              e.code == 403 ||
              e.code == 503 ||
              e.code == 404)) {
        return _loadDemoPack(subject: 'general', chapter: bundleId);
      }
      rethrow;
    } catch (_) {
      if (ApiConfig.allowDemoPacks) {
        return _loadDemoPack(subject: 'general', chapter: bundleId);
      }
      rethrow;
    }
  }

  Future<List<VlQuestion>> loadChallengePack(String challengeId) async {
    try {
      final questions = await _postWorkerList('/api/get-challenge', {
        'challengeId': challengeId,
        'initData': '',
      });
      if (questions.isEmpty) {
        throw PackLoadException('Challenge pack empty', code: 404);
      }
      return questions;
    } on PackLoadException catch (e) {
      if (ApiConfig.allowDemoPacks &&
          (e.code == 401 || e.code == 403 || e.code == 503)) {
        return _loadDemoPack(subject: 'biology', chapter: challengeId);
      }
      rethrow;
    } catch (_) {
      if (ApiConfig.allowDemoPacks) {
        return _loadDemoPack(subject: 'biology', chapter: challengeId);
      }
      rethrow;
    }
  }

  Future<List<VlQuestion>> loadH2hPack(String matchId) async {
    try {
      final questions = await _postWorkerList('/api/get-h2h', {
        'match_id': matchId,
        'initData': '',
      });
      if (questions.isEmpty) {
        throw PackLoadException('H2H pack empty', code: 404);
      }
      return questions;
    } on PackLoadException catch (e) {
      if (ApiConfig.allowDemoPacks &&
          (e.code == 401 || e.code == 403 || e.code == 503 || e.code == 402)) {
        return _loadDemoPack(subject: 'biology', chapter: matchId);
      }
      rethrow;
    } catch (_) {
      if (ApiConfig.allowDemoPacks) {
        return _loadDemoPack(subject: 'biology', chapter: matchId);
      }
      rethrow;
    }
  }

  Future<List<VlQuestion>> _postWorkerList(
    String path,
    Map<String, dynamic> payload,
  ) async {
    final uri = Uri.parse('${ApiConfig.workerUrl}$path');
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final res = await _client.post(
      uri,
      headers: headers,
      body: jsonEncode(payload),
    );

    Map<String, dynamic> body = {};
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {}

    if (res.statusCode == 402 ||
        res.statusCode == 403 ||
        res.statusCode == 429 ||
        res.statusCode == 401) {
      throw PackLoadException(
        (body['error'] ?? body['code'] ?? 'Worker request failed').toString(),
        code: res.statusCode,
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw PackLoadException(
        (body['error'] ?? 'Worker request failed (${res.statusCode})')
            .toString(),
        code: res.statusCode,
      );
    }

    final raw = body['questions'];
    if (raw is! List) {
      throw PackLoadException('Empty question payload', code: 404);
    }
    return raw
        .whereType<Map>()
        .map((e) => VlQuestion.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  List<VlQuestion> _filterBySubchapter(
    List<VlQuestion> pool,
    String subject,
    int grade,
    String? subchapter,
  ) {
    final normalized = pool
        .map((q) => VlQuestion(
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
            ))
        .toList();

    if (subchapter == null || subchapter.trim().isEmpty) return normalized;

    final needle = subchapter.toLowerCase().trim();
    final hit = normalized.where((q) {
      final a = q.subChapter.toLowerCase();
      final b = q.topic.toLowerCase();
      return a.contains(needle) ||
          needle.contains(a) ||
          b.contains(needle) ||
          needle.contains(b);
    }).toList();
    return hit.isNotEmpty ? hit : normalized;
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
        .map((e) => VlQuestion.fromJson(
              Map<String, dynamic>.from(e),
              subjectKey: subject,
            ))
        .toList();

    final bySubject = list.where((q) => q.subject == subject).toList();
    final pool = bySubject.isNotEmpty ? bySubject : list;
    return pool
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
