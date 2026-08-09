import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../data/study_data.dart';
import 'beishu_service.dart';

class AiResult {
  final bool success;
  final List<String> items;
  final String? error;

  const AiResult({
    required this.success,
    required this.items,
    this.error,
  });
}

class AiService {
  static const Duration _timeout = Duration(seconds: 25);

  static Future<AiResult> generateSentences({
    required StudyLevel level,
    required String word,
    required bool limitCount,
    required int targetLen,
    int count = 3,
  }) async {
    final userPrompt = StringBuffer()
      ..writeln('请为「$word」生成 $count 个中文句子，要求：')
      ..writeln('1. 难度适合${level.label}学生的水平，句子要自然流畅、通顺生动、内容充实')
      ..writeln('2. 每个句子都必须包含词语「$word」')
      ..writeln('3. 句子要完整通顺，使用正确的中文标点符号')
      ..writeln(
        limitCount
            ? '4. 每个句子的总字数（含标点）大约 $targetLen 字，可以写长一点、内容充实，不要过短，控制在 ${targetLen - 8} 到 ${targetLen + 8} 字之间，越接近 $targetLen 字越好'
            : '4. 字数不限，但每个句子不少于15个字',
      )
      ..writeln('5. 只输出句子本身，每行一个句子')
      ..writeln('6. 不要任何编号、引号、列表符号或多余内容');

    final res = await _getContent(userPrompt.toString());
    if (res.error != null || res.content == null) {
      return AiResult(success: false, items: const [], error: res.error);
    }
    final parsed = parseContent(res.content!, asWords: false);
    if (parsed.isEmpty) {
      return AiResult(
        success: false,
        items: const [],
        error: '无法解析 AI 返回的句子，原始内容：${_snippet(res.content!)}',
      );
    }
    return AiResult(success: true, items: parsed.take(count).toList());
  }

  static Future<AiResult> generateZuCi({
    required StudyLevel level,
    required String char,
    int count = 8,
  }) async {
    final userPrompt = StringBuffer()
      ..writeln('请为汉字「$char」组词，要求：')
      ..writeln('1. 生成 $count 个常见词语，难度适合${level.label}学生')
      ..writeln('2. 每个词语都必须包含「$char」这个字，长度2到4个字')
      ..writeln('3. 只输出词语本身，每行一个词语')
      ..writeln('4. 不要任何编号、引号、括号或多余内容');

    final res = await _getContent(userPrompt.toString());
    if (res.error != null || res.content == null) {
      return AiResult(success: false, items: const [], error: res.error);
    }
    final raw = parseContent(res.content!, asWords: true);
    final seen = <String>{};
    final words = raw
        .where((w) {
          final len = StudyData.charCount(w);
          return len >= 2 && len <= 6 && w.contains(char);
        })
        .where((w) => seen.add(w))
        .toList();
    if (words.isEmpty) {
      return AiResult(
        success: false,
        items: const [],
        error: 'AI 未返回包含「$char」的词语，原始内容：${_snippet(res.content!)}',
      );
    }
    return AiResult(success: true, items: words.take(count).toList());
  }

  /// 根据原文、识别文本与本地匹配度，生成 AI 点评。
  /// 返回的 error 非空表示 AI 点评失败，页面应降级为仅展示本地分数。
  static Future<({String? comment, String? error})> scoreRecitation({
    required String original,
    required String spoken,
    required double matchPercent,
    required String grade,
  }) async {
    if (original.trim().isEmpty) {
      return (comment: null, error: '原文为空，无法点评');
    }
    final aligned = BeishuService.alignSpokenToOriginal(original, spoken);
    final userPrompt = StringBuffer()
      ..writeln('我是一名学生，正在背诵下面的课文。请只指出我背错、背漏的地方。')
      ..writeln()
      ..writeln('【原文】')
      ..writeln(original)
      ..writeln()
      ..writeln('【我背诵的内容（语音识别结果，可能不准确）】')
      ..writeln(aligned.isEmpty ? '（未识别到内容）' : aligned)
      ..writeln()
      ..writeln('【匹配度】$matchPercent%　【等级】$grade')
      ..writeln()
      ..writeln('请按以下格式输出，不要输出总体评价、不要输出复习建议：')
      ..writeln('1. 背错的地方：与原文不一致的关键词，每个一行，附一句简短原因（如“把“的”读成“地””）。')
      ..writeln('2. 背漏的地方：原文里有、我漏背的关键词，每个一行。')
      ..writeln('3. 若没有背错也没有背漏，只输出“全对”。')
      ..writeln('语气温和鼓励，适合学生阅读，总字数不超过 120 字。');

    final res = await _getContent(
      userPrompt.toString(),
      temperature: 0.3,
      maxTokens: 512,
      timeout: const Duration(seconds: 10),
      maxAttempts: 1,
    );
    if (res.error != null || res.content == null) {
      return (comment: null, error: res.error ?? 'AI 点评失败');
    }
    return (comment: res.content!.replaceAll('*', '').trim(), error: null);
  }

  static Future<AiResult> testConnection({ApiProfile? profile}) async {
    final res = await _getContent(
      '你好，请只回复四个字：连接成功',
      maxTokens: 20,
      profile: profile,
    );
    if (res.error == null && res.content != null) {
      return const AiResult(success: true, items: [], error: '连接成功，模型可用');
    }
    return AiResult(success: false, items: const [], error: res.error ?? '连接失败');
  }

  static Future<({String? content, String? error})> _getContent(
    String userPrompt, {
    double temperature = 0.7,
    int maxTokens = 2048,
    Duration timeout = _timeout,
    int maxAttempts = 3,
    ApiProfile? profile,
  }) async {
    http.Response? last;
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(seconds: 2 * attempt));
      }
      try {
        final response = await _post(
          userPrompt,
          maxTokens: maxTokens,
          temperature: temperature,
          timeout: timeout,
          profile: profile,
        );
        if (response.statusCode == 200) {
          final content = _extractContentFromResponse(response, profile: profile);
          if (content == null || content.trim().isEmpty) {
            return (content: null, error: 'AI 返回内容为空');
          }
          return (content: content, error: null);
        }
        last = response;
        if (!const {429, 529, 503}.contains(response.statusCode)) break;
      } catch (e) {
        if (attempt == maxAttempts - 1) {
          return (content: null, error: '请求失败：$e');
        }
      }
    }
    return (content: null, error: '接口返回错误（${last?.statusCode}）：${_safeBody(last)}');
  }

  static Future<http.Response> _post(
    String userContent, {
    required int maxTokens,
    double temperature = 0.7,
    Duration timeout = _timeout,
    ApiProfile? profile,
  }) {
    final style = profile?.style ?? ApiConfig.style;
    final baseUrl = profile?.baseUrl ?? ApiConfig.baseUrl;
    final apiKey = profile?.apiKey ?? ApiConfig.apiKey;
    final model = profile?.model ?? ApiConfig.model;
    if (style == ApiStyle.anthropic) {
      final uri = Uri.parse('$baseUrl/v1/messages');
      return http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-api-key': apiKey,
              'anthropic-version': '2023-06-01',
            },
            body: jsonEncode({
              'model': model,
              'max_tokens': maxTokens,
              'temperature': temperature,
              'system': '你是一位专业的中文语文教师，只输出符合要求的内容，不输出任何多余说明。',
              'messages': [
                {'role': 'user', 'content': userContent},
              ],
            }),
          )
          .timeout(timeout);
    }
    final uri = Uri.parse('$baseUrl/chat/completions');
    return http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': model,
            'messages': [
              {
                'role': 'system',
                'content': '你是一位专业的中文语文教师，只输出符合要求的内容，不输出任何多余说明。',
              },
              {'role': 'user', 'content': userContent},
            ],
            'temperature': temperature,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(timeout);
  }

  static String? _extractContentFromResponse(
    http.Response response, {
    ApiProfile? profile,
  }) {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes))
        as Map<String, dynamic>;
    final style = profile?.style ?? ApiConfig.style;
    if (style == ApiStyle.anthropic) {
      return _extractContent(decoded['content']);
    }
    final choices = decoded['choices'] as List<dynamic>? ?? const [];
    if (choices.isEmpty) return null;
    return _extractContent(
      ((choices.first as Map<String, dynamic>)['message']
          as Map<String, dynamic>?)?['content'],
    );
  }

  static String? _extractContent(dynamic content) {
    if (content == null) return null;
    if (content is String) return content.isEmpty ? null : content;
    if (content is List) {
      final buffer = StringBuffer();
      for (final part in content) {
        if (part is Map<String, dynamic>) {
          final text = part['text'];
          if (text is String) buffer.write(text);
        }
      }
      return buffer.isEmpty ? null : buffer.toString();
    }
    return null;
  }

  static List<String> parseContent(String content, {bool asWords = false}) {
    final normalized = asWords
        ? content
            .replaceAll('，', ' ')
            .replaceAll('、', '\n')
            .replaceAll('；', '\n')
            .replaceAll(',', '\n')
        : content
            .replaceAll('。', '。\n')
            .replaceAll('！', '！\n')
            .replaceAll('？', '？\n')
            .replaceAll('；', '\n');
    final lines = normalized
        .split('\n')
        .map(_cleanLine)
        .where((line) => line.isNotEmpty)
        .toList();
    final seen = <String>{};
    final result = <String>[];
    for (final line in lines) {
      if (seen.add(line)) result.add(line);
    }
    return result;
  }

  static String _cleanLine(String line) {
    var text = line.trim();
    text = text.replaceFirst(RegExp(r'^\d+[.、)）]'), '');
    text = text.replaceFirst(RegExp(r'^[-*•·]'), '');
    text = text.replaceAll('“', '').replaceAll('”', '');
    text = text.replaceAll('「', '').replaceAll('」', '');
    text = text.replaceAll('"', '').replaceAll("'", '');
    text = text.replaceAll(RegExp(r'[，、；：]+$'), '');
    return text.trim();
  }

  static String _safeBody(http.Response? response) {
    if (response == null) return '无响应';
    final body = response.body;
    return body.length <= 300 ? body : '${body.substring(0, 300)}…';
  }

  static String _snippet(String content) {
    return content.length <= 150 ? content : '${content.substring(0, 150)}…';
  }
}
