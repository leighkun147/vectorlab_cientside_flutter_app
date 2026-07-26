import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';

class ExamBundleInfo {
  const ExamBundleInfo({
    required this.id,
    required this.title,
    required this.questionCount,
    this.folder = '',
  });

  final String id;
  final String title;
  final int questionCount;
  final String folder;

  factory ExamBundleInfo.fromJson(Map<String, dynamic> json) {
    return ExamBundleInfo(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Exam').toString(),
      questionCount: int.tryParse('${json['questionCount'] ?? 0}') ?? 0,
      folder: (json['folder'] ?? '').toString(),
    );
  }
}

class ExamCategory {
  const ExamCategory({
    required this.key,
    required this.label,
    required this.desc,
    required this.bundles,
  });

  final String key;
  final String label;
  final String desc;
  final List<ExamBundleInfo> bundles;

  factory ExamCategory.fromJson(Map<String, dynamic> json) {
    final bundles = (json['bundles'] as List? ?? [])
        .whereType<Map>()
        .map((e) => ExamBundleInfo.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return ExamCategory(
      key: (json['key'] ?? '').toString(),
      label: (json['label'] ?? json['key'] ?? '').toString(),
      desc: (json['desc'] ?? '').toString(),
      bundles: bundles,
    );
  }
}

class ExamsCatalogRepository {
  ExamsCatalogRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  List<ExamCategory>? _cache;

  Future<List<ExamCategory>> load() async {
    if (_cache != null) return _cache!;

    try {
      final uri = Uri.parse(
        '${ApiConfig.uiConfigCdnUrl.replaceAll(RegExp(r'/$'), '')}/exams-catalog/latest.json',
      );
      final res = await _client.get(uri);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        _cache = _parse(data);
        if (_cache!.isNotEmpty) return _cache!;
      }
    } catch (_) {}

    final raw = await rootBundle.loadString('assets/data/demo_exams_catalog.json');
    _cache = _parse(jsonDecode(raw) as Map<String, dynamic>);
    return _cache!;
  }

  List<ExamCategory> _parse(Map<String, dynamic> data) {
    final cats = data['categories'];
    if (cats is! List) return const [];
    return cats
        .whereType<Map>()
        .map((e) => ExamCategory.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
