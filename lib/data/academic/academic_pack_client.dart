/// Orchestrator get-pack client — TMA `fetchPackViaWorker` (exact r2Key, 1 Class B).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../question_pack_service.dart' show PackLoadException;
import 'academic_pack_crypto.dart';

/// Credit intent estimates (TMA `creditDelta` defaults) — header only.
abstract final class PackCreditEstimates {
  static const study = 3;
  static const exam = 2;
  static const pastExam = 14;
  static const learn = 1;
  static const challenge = 5;
  static const h2h = 5;
}

/// TMA `withCreditReservation` — AppController installs this so every pack
/// peels the local 20-credit chunk before the orchestrator afford check.
typedef PackCreditGuard = Future<Map<String, dynamic>> Function(
  int estimatedCost,
  Future<Map<String, dynamic>> Function() run,
);

class AcademicPackClient {
  AcademicPackClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String? authToken;
  PackCreditGuard? creditGuard;

  /// Play tester: pack fetches send no credit intent and skip the local reserve.
  bool waiveCredits = false;

  /// One in-flight orchestrator pack fetch (plus UI-level gates).
  Future<void>? _inFlight;

  Future<Map<String, dynamic>> fetchPack({
    required String packType,
    required String r2Key,
    Map<String, dynamic>? body,
    int? creditIntent,
  }) async {
    while (_inFlight != null) {
      try {
        await _inFlight;
      } catch (_) {}
    }
    final done = Completer<void>();
    _inFlight = done.future;
    try {
      final intent = waiveCredits ? 0 : (creditIntent ?? _estimate(packType));
      final guard = creditGuard;
      Future<Map<String, dynamic>> run() => _fetchPackUnlocked(
            packType: packType,
            r2Key: r2Key,
            body: body,
            creditIntent: intent,
          );
      if (guard == null) return await run();
      return await guard(intent, run);
    } finally {
      done.complete();
      _inFlight = null;
    }
  }

  int _estimate(String packType) {
    switch (packType) {
      case 'past_exam':
        return PackCreditEstimates.pastExam;
      case 'exam':
        return PackCreditEstimates.exam;
      case 'learn':
        return PackCreditEstimates.learn;
      default:
        return PackCreditEstimates.study;
    }
  }

  Future<Map<String, dynamic>> _fetchPackUnlocked({
    required String packType,
    required String r2Key,
    Map<String, dynamic>? body,
    required int creditIntent,
  }) async {
    final base = ApiConfig.workerUrl.replaceAll(RegExp(r'/$'), '');
    final path =
        '/api/get-pack/${Uri.encodeComponent(packType)}/${Uri.encodeComponent(r2Key)}';
    final uri = Uri.parse('$base$path');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (authToken != null && authToken!.isNotEmpty)
        'Authorization': 'Bearer $authToken',
      if (creditIntent > 0) 'X-Credit-Intent': '$creditIntent',
    };
    final payload = <String, dynamic>{
      'packType': packType,
      'r2Key': r2Key,
      'initData': '',
      'credit_intent': creditIntent,
      ...?body,
    };

    debugPrint('[VL] get-pack $packType key=$r2Key');
    final res = await _client.post(
      uri,
      headers: headers,
      body: jsonEncode(payload),
    );

    Map<String, dynamic> json = {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) json = Map<String, dynamic>.from(decoded);
    } catch (_) {}

    if (res.statusCode == 402 ||
        res.statusCode == 403 ||
        res.statusCode == 429 ||
        res.statusCode == 404) {
      throw PackLoadException(
        (json['error'] ?? json['message'] ?? 'Pack load failed (${res.statusCode})')
            .toString(),
        code: res.statusCode,
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw PackLoadException(
        (json['error'] ?? 'Worker pack fetch failed (${res.statusCode})')
            .toString(),
        code: res.statusCode,
      );
    }

    final resolved = resolvePackPayload(json, r2Key);
    final charged = res.headers['x-credit-cost'];
    if (charged != null) resolved['__creditCost'] = charged;
    return resolved;
  }
}

final academicPackClient = AcademicPackClient();
