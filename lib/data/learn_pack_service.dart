/// Mirrors TMA `learnCdn.js` — exact learning_cards r2Key + decrypt.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/study_models.dart';
import 'academic/academic_keys.dart';
import 'academic/academic_pack_client.dart';
import 'question_pack_service.dart';

class LearnPackService {
  LearnPackService({AcademicPackClient? packs})
      : _packs = packs ?? academicPackClient;

  final AcademicPackClient _packs;
  String? authToken;

  void syncAuth(String? token) {
    authToken = token;
    _packs.authToken = token;
  }

  void setWaiveCredits(bool value) {
    _packs.waiveCredits = value;
  }

  Future<List<LearnCard>> loadLearnCards({
    required int grade,
    required String subjectKey,
    required String subjectLabel,
    required String unit,
    required String topic,
    String? hubFolder,
    bool nested = false,
    List<TopicNode>? topics,
  }) async {
    final r2Key = buildLearnKey(
      grade: grade,
      subjectKey: subjectKey,
      subjectLabel: subjectLabel,
      unit: unit,
      topic: topic,
      hubFolder: hubFolder,
      nested: nested,
      topics: topics,
    );

    try {
      _packs.authToken = authToken;
      final raw = await _packs.fetchPack(
        packType: 'learn',
        r2Key: r2Key,
        body: {
          'gradeLabel': gradeFolder(grade),
          'subjectLabel': subjectFolder(subjectKey, subjectLabel),
          'unit': unit,
          'topic': topic,
        },
        creditIntent: PackCreditEstimates.learn,
      );

      final returnedKey = (raw['r2Key'] ?? '').toString();
      if (returnedKey.isNotEmpty && returnedKey != r2Key) {
        throw PackLoadException(
          'Wrong learning pack returned. Sign out and try again.',
          code: 409,
        );
      }

      final cards = _cardsFromBody(raw);
      debugPrint(
        '[VL] learn pack $r2Key → ${cards.length} cards',
      );
      return cards;
    } on PackLoadException catch (e) {
      if (e.code == 404) return const [];
      rethrow;
    }
  }

  List<LearnCard> _cardsFromBody(Map<String, dynamic> data) {
    final packType = (data['packType'] ?? '').toString();
    if (packType == 'study' || packType == 'exam') return const [];
    final raw = data['cards'];
    if (raw is! List) return const [];
    return [
      for (var i = 0; i < raw.length; i++)
        if (raw[i] is Map)
          _normalizeCard(Map<String, dynamic>.from(raw[i] as Map), i),
    ];
  }

  LearnCard _normalizeCard(Map<String, dynamic> c, int i) {
    final rawType =
        (c['type'] ?? c['card_type'] ?? 'theory_text').toString().toLowerCase();
    if (c['type'] != null && c['payload'] is Map) {
      return LearnCard(
        id: 'c$i',
        type: rawType,
        payload: Map<String, dynamic>.from(c['payload'] as Map),
      );
    }
    if (c['card_type'] != null) {
      return LearnCard(id: 'c$i', type: rawType, payload: c);
    }
    final hasContent = c['text'] != null ||
        c['question'] != null ||
        c['statement'] != null ||
        c['sentence'] != null;
    if (hasContent) {
      return LearnCard(id: 'c$i', type: rawType, payload: c);
    }
    return LearnCard(
      id: 'c$i',
      type: 'theory_text',
      payload: {'text': jsonEncode(c)},
    );
  }
}

final learnPackService = LearnPackService();
