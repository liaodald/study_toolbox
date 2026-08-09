import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';

import '../config/api_config.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum MediaType { image, video, document }

class ChatAttachment {
  const ChatAttachment({
    required this.name,
    required this.path,
    required this.mimeType,
    required this.mediaType,
  });

  final String name;
  final String path;
  final String mimeType;
  final MediaType mediaType;

  static MediaType classify(String mime) {
    if (mime.startsWith('image/')) return MediaType.image;
    if (mime.startsWith('video/')) return MediaType.video;
    return MediaType.document;
  }

  static Future<ChatAttachment> fromFile({
    required String path,
    required String name,
    String? mimeType,
  }) async {
    final mime = mimeType ?? lookupMimeType(path) ?? 'application/octet-stream';
    return ChatAttachment(
      name: name,
      path: path,
      mimeType: mime,
      mediaType: classify(mime),
    );
  }
}

enum ChatRole { user, assistant }

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    this.attachments = const [],
    this.isError = false,
  });

  final ChatRole role;
  final String text;
  final List<ChatAttachment> attachments;
  final bool isError;

  ChatMessage copyWith({String? text, bool? isError}) {
    return ChatMessage(
      role: role,
      text: text ?? this.text,
      attachments: attachments,
      isError: isError ?? this.isError,
    );
  }
}

class ChatService {
  static const Duration _timeout = Duration(seconds: 180);

  /// Streams the assistant reply given a conversation history.
  /// Returns the full assistant text once complete.
  static Future<String> send(
    List<ChatMessage> history, {
    void Function(String delta)? onDelta,
    ApiProfile? profile,
    bool searchEnabled = true,
  }) async {
    final style = profile?.style ?? ApiConfig.style;
    final baseUrl = profile?.baseUrl ?? ApiConfig.baseUrl;
    final apiKey = profile?.apiKey ?? ApiConfig.apiKey;
    final model = profile?.model ?? ApiConfig.model;

    final systemPrompt = searchEnabled
        ? '你是一位热心、专业的智能学习助手，帮助用户解答问题、讲解知识。'
            '你已开启联网搜索能力，当问题涉及实时信息（如日期、天气、新闻、时事、'
            '最新资料等）时，务必使用网络搜索获取准确信息后再回答，并可在回答中引用来源。'
            '对于用户上传的图片、视频、文件名与内容，请进行识别和分析，回答清晰、准确、有条理。'
        : '你是一位热心、专业的智能学习助手，帮助用户解答问题、讲解知识。'
            '对于用户上传的图片、视频、文件名与内容，请进行识别和分析，回答清晰、准确、有条理。';

    final messages = <Map<String, dynamic>>[
      for (final m in history) await _buildMessage(m, style),
    ];

    final uri = style == ApiStyle.anthropic
        ? Uri.parse('$baseUrl/v1/messages')
        : Uri.parse('$baseUrl/chat/completions');

    final headers = style == ApiStyle.anthropic
        ? <String, String>{
            'Content-Type': 'application/json',
            'x-api-key': apiKey,
            'anthropic-version': '2023-06-01',
          }
        : <String, String>{
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          };

    final Map<String, dynamic> payload;
    if (style == ApiStyle.anthropic) {
      payload = {
        'model': model,
        'max_tokens': 4096,
        'system': systemPrompt,
        'messages': messages,
        'stream': true,
        if (searchEnabled)
          'tools': [
            {'type': 'web_search_20250305', 'name': 'web_search', 'max_uses': 3},
          ],
      };
    } else {
      payload = {
        'model': model,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          ...messages,
        ],
        'stream': true,
        if (searchEnabled)
          'tools': [
            {
              'type': 'web_search',
              'web_search': {
                'enable': true,
                'search_result': true,
                'count': 5,
              },
            },
          ],
      };
    }

    final buffer = StringBuffer();
    final client = http.Client();
    try {
      final request = http.Request('POST', uri)
        ..headers.addAll(headers)
        ..body = jsonEncode(payload);
      final streamed = await client.send(request).timeout(_timeout);

      if (streamed.statusCode != 200) {
        final body = await streamed.stream.bytesToString();
        throw ApiException('接口错误（${streamed.statusCode}）：${_safeBody(body)}');
      }

      await for (final delta in _sseDeltas(streamed.stream, style)) {
        buffer.write(delta);
        onDelta?.call(delta);
      }
      return buffer.toString();
    } finally {
      client.close();
    }
  }

  static Future<Map<String, dynamic>> _buildMessage(
    ChatMessage m,
    ApiStyle style,
  ) async {
    final role = m.role == ChatRole.user ? 'user' : 'assistant';

    // OpenAI-compatible: flat content string.
    if (style != ApiStyle.anthropic) {
      if (m.attachments.isEmpty || m.role != ChatRole.user) {
        return {'role': role, 'content': m.text};
      }
      final parts = <Map<String, dynamic>>[];
      if (m.text.isNotEmpty) {
        parts.add({'type': 'text', 'text': m.text});
      }
      for (final att in m.attachments) {
        if (att.mediaType != MediaType.image) continue;
        parts.add({
          'type': 'image_url',
          'image_url': {
            'url': 'data:${att.mimeType};base64,${await _readB64(att.path)}',
          },
        });
      }
      if (parts.isEmpty) return {'role': role, 'content': m.text};
      parts.add({'type': 'text', 'text': _attachmentSummary(m)});
      return {'role': role, 'content': parts};
    }

    // Anthropic-compatible: content as list of blocks.
    if (m.attachments.isEmpty || m.role != ChatRole.user) {
      return {'role': role, 'content': m.text};
    }
    final blocks = <Map<String, dynamic>>[];
    if (m.text.isNotEmpty) blocks.add({'type': 'text', 'text': m.text});
    for (final att in m.attachments) {
      if (att.mediaType == MediaType.image) {
        blocks.add({
          'type': 'image',
          'source': {
            'type': 'base64',
            'media_type': att.mimeType,
            'data': await _readB64(att.path),
          },
        });
      } else {
        blocks.add({
          'type': 'document',
          'source': {
            'type': 'base64',
            'media_type': att.mimeType,
            'data': await _readB64(att.path),
          },
        });
      }
      blocks.add({'type': 'text', 'text': '附件：${att.name}（${att.mimeType}）'});
    }
    return {'role': role, 'content': blocks};
  }

  static String _attachmentSummary(ChatMessage m) {
    final names = m.attachments.map((a) => '「${a.name}」(${a.mimeType})').join('、');
    if (m.text.isEmpty) {
      return '请分析我上传的附件：$names';
    }
    return names;
  }

  static Future<String> _readB64(String path) {
    return compute(_encodeFileB64, path);
  }

  static String _encodeFileB64(String path) {
    final bytes = File(path).readAsBytesSync();
    return base64Encode(bytes);
  }

  static Stream<String> _sseDeltas(
    Stream<List<int>> bodyStream,
    ApiStyle style,
  ) async* {
    final decoded = utf8.decoder.bind(bodyStream);
    final lines = LineSplitter().bind(decoded);
    await for (final line in lines) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;
      final data = trimmed.substring(5).trim();
      if (data.isEmpty || data == '[DONE]') continue;
      final String? delta;
      try {
        final map = jsonDecode(data) as Map<String, dynamic>;
        delta = _extractDelta(map, style);
      } catch (_) {
        continue;
      }
      if (delta != null && delta.isNotEmpty) yield delta;
    }
  }

  static String? _extractDelta(Map<String, dynamic> map, ApiStyle style) {
    if (style == ApiStyle.anthropic) {
      if (map['type'] != 'content_block_delta') return null;
      final delta = map['delta'];
      if (delta is Map && delta['type'] == 'text_delta') {
        return delta['text'] as String?;
      }
      return null;
    }
    final choices = map['choices'] as List<dynamic>? ?? const [];
    if (choices.isEmpty) return null;
    final delta = (choices.first as Map<String, dynamic>)['delta'];
    if (delta is Map && delta['content'] is String) {
      return delta['content'] as String;
    }
    return null;
  }

  static String _safeBody(String body) {
    return body.length <= 300 ? body : '${body.substring(0, 300)}…';
  }
}