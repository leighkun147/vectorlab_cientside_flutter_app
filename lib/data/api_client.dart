import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

typedef OnSessionExpired = void Function(String message);

/// Thin CF Worker client — mirrors TMA `api.js` auth + fetch helpers.
class ApiClient {
  ApiClient({
    http.Client? client,
    this.onSessionExpired,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  OnSessionExpired? onSessionExpired;
  String? authToken;

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = ApiConfig.apiBaseUrl.replaceAll(RegExp(r'/$'), '');
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? query,
    bool withAuth = true,
  }) {
    return _send('GET', path, query: query, withAuth: withAuth);
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
  }) {
    return _send('POST', path, body: body);
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
  }) {
    return _send('DELETE', path, body: body);
  }

  /// Login Widget payload → backend (endpoint to be deployed on CF).
  Future<Map<String, dynamic>> telegramLogin(Map<String, dynamic> widgetPayload) {
    return post('/api/auth/telegram-login', body: widgetPayload);
  }

  /// Shared Play tester password. The digits are checked in D1; this call
  /// does not send a Bearer token, and a rejection must not expire a session.
  Future<Map<String, dynamic>> playTesterLogin(String password) {
    return _send(
      'POST',
      '/api/auth/play-tester',
      body: {'password': password},
      withAuth: false,
    );
  }

  Future<Map<String, dynamic>> fetchProfile() => get('/api/user/profile');

  /// TMA-aligned single hydrate: users JOIN boot_config (Bearer JWT).
  Future<Map<String, dynamic>> fetchBoot() => get('/api/boot');

  /// One D1 read of `study_plans` for grade + stream + season.
  /// Week index itself comes from boot `curriculum.effective_week_index`.
  Future<Map<String, dynamic>> fetchStudyPlan({
    required int grade,
    required String stream,
    required String period,
    required String planPeriod,
  }) {
    return get('/api/study-plan', query: {
      'grade': '$grade',
      'stream': stream,
      'period': period,
      'plan_period': planPeriod,
    });
  }

  Future<Map<String, dynamic>> fetchCredits() => get('/api/credits');

  /// Same body the Mini App posts from `creditDelta.js`.
  Future<Map<String, dynamic>> syncProfile(Map<String, dynamic> body) {
    return post('/api/profile/sync', body: body);
  }

  /// Live Telegram channel membership (bypasses the local receipt).
  Future<Map<String, dynamic>> verifyChannelMembership() {
    return post('/api/channel/verify', body: {});
  }

  /// Unban if kicked and return a fresh invite URL.
  Future<Map<String, dynamic>> prepareChannelJoin() {
    return post('/api/channel/prepare-join', body: {});
  }

  /// TMA `createPeerChallengeInvite` — Worker returns the Mini App share URL.
  Future<Map<String, dynamic>> createPeerChallengeInvite(
    Map<String, dynamic> payload,
  ) {
    return post('/api/invites/peer-challenge', body: {
      ...payload,
      'sendCard': true,
    });
  }

  /// TMA `createOlympiadInvite`. Omit [olympiadId] to share the Olympiads hub.
  Future<Map<String, dynamic>> createOlympiadInvite({String? olympiadId}) {
    final id = olympiadId?.trim() ?? '';
    return post('/api/invites/olympiad', body: {
      'sendCard': true,
      if (id.isNotEmpty) 'olympiadId': id,
    });
  }

  /// TMA `createProfileShareCard`.
  Future<Map<String, dynamic>> createProfileShareCard(String targetUid) {
    return post('/api/profile/share-card', body: {'targetUid': targetUid});
  }

  /// TMA `createQuestionShareCard`.
  Future<Map<String, dynamic>> createQuestionShareCard(
    Map<String, dynamic> payload,
  ) {
    return post('/api/questions/share-card', body: payload);
  }

  /// Chapter inventory for create-UI sliders (TMA `fetchChallengeAvailableCount`).
  Future<Map<String, dynamic>> fetchChallengeAvailableCount({
    required String subject,
    required int grade,
    required String chapter,
    String? subChapter,
  }) {
    return get('/api/challenge/available-count', query: {
      'subject': subject,
      'grade': '$grade',
      'chapter': chapter,
      if (subChapter != null && subChapter.isNotEmpty) 'subChapter': subChapter,
    });
  }

  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> body) {
    return post('/api/user/update', body: body);
  }

  Future<Map<String, dynamic>> completeSession(Map<String, dynamic> payload) {
    return post('/api/session/complete', body: payload);
  }

  Future<Map<String, dynamic>> completeSessionBatch(
    List<Map<String, dynamic>> sessions,
  ) {
    return post('/api/session/complete-batch', body: {'sessions': sessions});
  }

  Future<Map<String, dynamic>> fetchLeaderboard({
    String grade = 'overall',
    int limit = 50,
    bool withAuth = true,
  }) {
    return get('/api/leaderboard', query: {
      'grade': grade,
      'limit': '$limit',
    }, withAuth: withAuth);
  }

  /// TMA `h2hPickGhost` — ghost + question_ids + botPlan (no h2h_matches row).
  Future<Map<String, dynamic>> h2hPickGhost({
    required String subject,
    required String chapter,
    required int questionCount,
    required int grade,
    String? subChapter,
  }) {
    return post('/api/h2h/pick-ghost', body: {
      'subject': subject,
      'chapter': chapter,
      'questionCount': questionCount,
      'grade': grade,
      if (subChapter != null && subChapter.isNotEmpty) 'subChapter': subChapter,
    });
  }

  /// 3rd lobby idle leave — deducts credits server-side (TMA `h2hLobbyIdlePenalty`).
  Future<Map<String, dynamic>> h2hLobbyIdlePenalty() {
    return post('/api/h2h/lobby-idle-penalty', body: {});
  }

  /// TMA `submitChallengeAnswers` — client-graded score write.
  Future<Map<String, dynamic>> submitChallenge({
    required String challengeId,
    required int correct,
    required int total,
    required int scorePercent,
    required int timeTakenSeconds,
    String? avatar,
  }) {
    return post('/api/challenge/submit', body: {
      'challenge_id': challengeId.trim().toUpperCase(),
      'correct': correct,
      'total': total,
      'score_percent': scorePercent,
      'time_taken_seconds': timeTakenSeconds,
      if (avatar != null && avatar.isNotEmpty) 'avatar': avatar,
    });
  }

  /// TMA `fetchChallengeDetails`.
  Future<Map<String, dynamic>> fetchChallengeDetails(String challengeId) {
    final id = challengeId.trim().toUpperCase();
    return get('/api/challenge/$id');
  }

  /// TMA `fetchChallengeHistory`.
  Future<Map<String, dynamic>> fetchChallengeHistory({int limit = 3}) {
    return get('/api/user/challenge-history', query: {'limit': '$limit'});
  }

  Future<Map<String, dynamic>> olympiadsActive() => get('/api/olympiads/active');

  Future<Map<String, dynamic>> olympiadsLeaderboard({String? id}) {
    return get('/api/olympiads/leaderboard', query: {
      if (id != null && id.isNotEmpty) 'id': id,
    });
  }

  Future<Map<String, dynamic>> olympiadRegister(String olympiadId) {
    return post('/api/olympiad/register', body: {'olympiadId': olympiadId});
  }

  Future<Map<String, dynamic>> olympiadStartAck(String olympiadId) {
    return post('/api/olympiad/start-ack', body: {'olympiadId': olympiadId});
  }

  Future<Map<String, dynamic>> olympiadSubmit({
    required String olympiadId,
    required List<dynamic> answers,
    required int score,
    int? timeTakenSeconds,
    bool backup = false,
  }) {
    return post(
      backup ? '/api/olympiad/submit-backup' : '/api/olympiad/submit',
      body: {
        'olympiadId': olympiadId,
        'answers': answers,
        'score': score,
        if (timeTakenSeconds != null) 'timeTakenSeconds': timeTakenSeconds,
      },
    );
  }

  Future<Map<String, dynamic>> olympiadBundle(String bundleName) {
    return get('/api/olympiads/bundle/$bundleName');
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool withAuth = true,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = authToken;
    if (withAuth && token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final uri = _uri(path, query);
    late http.Response res;
    switch (method) {
      case 'GET':
        res = await _client.get(uri, headers: headers);
      case 'DELETE':
        res = await _client.delete(
          uri,
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        );
      default:
        res = await _client.post(
          uri,
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        );
    }

    Map<String, dynamic> json = {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {}

    if (res.statusCode == 401) {
      final code = json['code']?.toString();
      final err = ApiException(
        (json['message'] ?? json['error'] ?? 'Unauthorized').toString(),
        statusCode: 401,
        code: code,
      );
      // Expired / invalid JWT on an authenticated call. Login rejections
      // (tester password) must not be treated as a dead session.
      if (withAuth) {
        onSessionExpired?.call('Session expired. Sign in again.');
      }
      throw err;
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException(
        (json['error'] ?? 'API ${res.statusCode}').toString(),
        statusCode: res.statusCode,
        code: json['code']?.toString(),
      );
    }

    return json;
  }
}
