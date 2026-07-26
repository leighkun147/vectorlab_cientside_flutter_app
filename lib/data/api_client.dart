import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;
  final String? code;

  bool get isSessionSuperseded =>
      statusCode == 401 &&
      (code == 'SESSION_SUPERSEDED' ||
          message.toLowerCase().contains('another device') ||
          message.toLowerCase().contains('session'));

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
  }) {
    return _send('GET', path, query: query);
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
  }) {
    return _send('POST', path, body: body);
  }

  Future<Map<String, dynamic>> delete(String path) {
    return _send('DELETE', path);
  }

  /// Login Widget payload → backend (endpoint to be deployed on CF).
  Future<Map<String, dynamic>> telegramLogin(Map<String, dynamic> widgetPayload) {
    return post('/api/auth/telegram-login', body: widgetPayload);
  }

  Future<Map<String, dynamic>> fetchProfile() => get('/api/user/profile');

  Future<Map<String, dynamic>> fetchCredits() => get('/api/credits');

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
  }) {
    return get('/api/leaderboard', query: {
      'grade': grade,
      'limit': '$limit',
    });
  }

  Future<Map<String, dynamic>> h2hMatchmake({
    required String subject,
    required String chapter,
    required int questionCount,
  }) {
    return post('/api/h2h/matchmake', body: {
      'subject': subject,
      'chapter': chapter,
      'questionCount': questionCount,
    });
  }

  Future<Map<String, dynamic>> h2hStart(String matchId) {
    return post('/api/h2h/$matchId/start');
  }

  Future<Map<String, dynamic>> h2hGet(String matchId) {
    return get('/api/h2h/$matchId');
  }

  Future<Map<String, dynamic>> h2hAnswer(
    String matchId, {
    required int questionIndex,
    required String result,
  }) {
    return post('/api/h2h/$matchId/answer', body: {
      'questionIndex': questionIndex,
      'result': result,
    });
  }

  Future<Map<String, dynamic>> h2hAbandon(String matchId) {
    return post('/api/h2h/$matchId/abandon');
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
    int? timeTakenSeconds,
    bool backup = false,
  }) {
    return post(
      backup ? '/api/olympiad/submit-backup' : '/api/olympiad/submit',
      body: {
        'olympiadId': olympiadId,
        'answers': answers,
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
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final uri = _uri(path, query);
    late http.Response res;
    switch (method) {
      case 'GET':
        res = await _client.get(uri, headers: headers);
      case 'DELETE':
        res = await _client.delete(uri, headers: headers);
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
        (json['error'] ?? 'Unauthorized').toString(),
        statusCode: 401,
        code: code,
      );
      if (err.isSessionSuperseded) {
        onSessionExpired?.call(
          'Your account was logged in from another device.',
        );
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
