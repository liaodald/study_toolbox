import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class RecitationText {
  final String id;
  final String title;
  final String content;
  final DateTime createdAt;

  const RecitationText({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  factory RecitationText.fromJson(Map<String, dynamic> json) => RecitationText(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        content: json['content'] as String? ?? '',
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0),
      );
}

class RecitationRecord {
  final String id;
  final String textId;
  final String textTitle;
  final String original;
  final String spoken;
  final double matchPercent;
  final String grade;
  final String aiComment;
  final DateTime createdAt;

  const RecitationRecord({
    required this.id,
    required this.textId,
    required this.textTitle,
    required this.original,
    required this.spoken,
    required this.matchPercent,
    required this.grade,
    required this.aiComment,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'textId': textId,
        'textTitle': textTitle,
        'original': original,
        'spoken': spoken,
        'matchPercent': matchPercent,
        'grade': grade,
        'aiComment': aiComment,
        'createdAt': createdAt.toIso8601String(),
      };

  factory RecitationRecord.fromJson(Map<String, dynamic> json) =>
      RecitationRecord(
        id: json['id'] as String? ?? '',
        textId: json['textId'] as String? ?? '',
        textTitle: json['textTitle'] as String? ?? '',
        original: json['original'] as String? ?? '',
        spoken: json['spoken'] as String? ?? '',
        matchPercent: (json['matchPercent'] as num? ?? 0).toDouble(),
        grade: json['grade'] as String? ?? '',
        aiComment: json['aiComment'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

class GradeConfig {
  final double excellent;
  final double good;
  final double medium;

  const GradeConfig({
    this.excellent = 95,
    this.good = 90,
    this.medium = 80,
  });

  GradeConfig copyWith({double? excellent, double? good, double? medium}) {
    return GradeConfig(
      excellent: excellent ?? this.excellent,
      good: good ?? this.good,
      medium: medium ?? this.medium,
    );
  }

  bool validate() {
    return excellent > good &&
        good > medium &&
        excellent <= 100 &&
        good > 0 &&
        medium >= 0;
  }

  String describe() {
    return '优秀 ≥$excellent% · 良好 ≥$good% · 中等 ≥$medium% · 不合格 <$medium%';
  }

  Map<String, dynamic> toJson() => {
        'excellent': excellent,
        'good': good,
        'medium': medium,
      };

  factory GradeConfig.fromJson(Map<String, dynamic> json) => GradeConfig(
        excellent: (json['excellent'] as num? ?? 95).toDouble(),
        good: (json['good'] as num? ?? 90).toDouble(),
        medium: (json['medium'] as num? ?? 80).toDouble(),
      );
}

class BeishuStorage {
  static const String _kTexts = 'beishu_texts';
  static const String _kRecords = 'beishu_records';
  static const String _kGradeConfig = 'beishu_grade_config';

  static Future<List<RecitationText>> loadTexts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kTexts);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => RecitationText.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveText(RecitationText text) async {
    final texts = await loadTexts();
    final idx = texts.indexWhere((t) => t.id == text.id);
    if (idx >= 0) {
      texts[idx] = text;
    } else {
      texts.insert(0, text);
    }
    await _saveTexts(texts);
  }

  static Future<void> deleteText(String id) async {
    final texts = await loadTexts();
    texts.removeWhere((t) => t.id == id);
    await _saveTexts(texts);
  }

  static Future<void> _saveTexts(List<RecitationText> texts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kTexts,
      jsonEncode(texts.map((t) => t.toJson()).toList()),
    );
  }

  static Future<List<RecitationRecord>> loadRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRecords);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => RecitationRecord.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveRecord(RecitationRecord record) async {
    final records = await loadRecords();
    records.insert(0, record);
    if (records.length > 10) records.removeRange(10, records.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kRecords,
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }

  /// 按 id 覆盖已有记录（用于异步补写 AI 点评）；不存在则插入，保持 10 条上限。
  static Future<void> updateRecord(RecitationRecord record) async {
    final records = await loadRecords();
    final idx = records.indexWhere((r) => r.id == record.id);
    if (idx >= 0) {
      records[idx] = record;
    } else {
      records.insert(0, record);
    }
    if (records.length > 10) records.removeRange(10, records.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kRecords,
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }

  static Future<void> deleteRecord(String id) async {
    final records = await loadRecords();
    records.removeWhere((r) => r.id == id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kRecords,
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }

  static Future<GradeConfig> loadGradeConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kGradeConfig);
    if (raw == null || raw.isEmpty) return const GradeConfig();
    try {
      final config = GradeConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return config.validate() ? config : const GradeConfig();
    } catch (_) {
      return const GradeConfig();
    }
  }

  static Future<void> saveGradeConfig(GradeConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kGradeConfig, jsonEncode(config.toJson()));
  }
}
