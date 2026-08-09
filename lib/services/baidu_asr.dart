import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'asr_utils.dart';

/// 百度智能云「短语音识别标准版」WebAPI 客户端。
///
/// 参考：https://cloud.baidu.com/doc/SPEECH/s/5k38lxfic
/// 流程：先用 API Key / Secret Key 换取 access_token，再 POST 音频 JSON 转写。
class BaiduAsr {
  static const String _tokenUrl = 'https://aip.baidubce.com/oauth/2.0/token';
  static const String _asrUrl = 'https://vop.baidu.com/server_api';

  static const Duration _timeout = Duration(seconds: 30);

  /// 单次请求音频最长秒数（百度短语音限 60s，预留余量取 55s）。
  static const int kMaxSessionSeconds = 55;

  /// 生成 OAuth 换取 access_token 的地址（便于测试）。
  static Uri buildTokenUrl({required String apiKey, required String secretKey}) {
    return Uri.parse(_tokenUrl).replace(queryParameters: {
      'grant_type': 'client_credentials',
      'client_id': apiKey,
      'client_secret': secretKey,
    });
  }

  /// 解析一帧识别响应。返回 error 表示请求失败；返回 text 表示有结果；
  /// 两者均为 null 表示没有识别到内容。
  static ({String? text, String? error}) parseResult(
    Map<String, dynamic> json,
  ) {
    final errNo = json['err_no'];
    if (errNo is int && errNo != 0) {
      return (text: null, error: '百度识别失败（$errNo）：${json['err_msg']}');
    }
    final result = json['result'];
    if (result is List && result.isNotEmpty) {
      final text = result.first.toString().trim();
      if (text.isNotEmpty) return (text: text, error: null);
    }
    return (text: null, error: null);
  }

  static Future<({String? text, String? error})> transcribe({
    required String apiKey,
    required String secretKey,
    required Uint8List pcm,
    String? cuid,
  }) async {
    final httpClient = http.Client();
    try {
      final String token;
      try {
        final tokenRes = await httpClient
            .get(buildTokenUrl(apiKey: apiKey, secretKey: secretKey))
            .timeout(_timeout);
        if (tokenRes.statusCode != 200) {
          return (
            text: null,
            error: '百度获取 access_token 失败（HTTP ${tokenRes.statusCode}）',
          );
        }
        final tokenJson = jsonDecode(tokenRes.body);
        if (tokenJson is! Map<String, dynamic>) {
          return (text: null, error: '百度获取 access_token 响应异常');
        }
        token = tokenJson['access_token'] as String? ?? '';
        if (token.isEmpty) {
          final desc = tokenJson['error_description'];
          return (text: null, error: '百度鉴权失败：$desc');
        }
      } on Exception catch (e) {
        return (text: null, error: '百度获取 access_token 异常：$e');
      }

      final parts = <String>[];
      final segments = splitPcmByDuration(pcm, maxSeconds: kMaxSessionSeconds);
      for (final segment in segments) {
        final body = jsonEncode({
          'format': 'pcm',
          'rate': 16000,
          'channel': 1,
          'cuid': cuid ?? 'study_toolbox',
          'token': token,
          'speech': base64Encode(segment),
          'len': segment.lengthInBytes,
        });
        final res = await httpClient
            .post(
              Uri.parse(_asrUrl),
              headers: {'Content-Type': 'application/json'},
              body: body,
            )
            .timeout(_timeout);
        if (res.statusCode != 200) {
          return (
            text: null,
            error: '百度识别请求失败（HTTP ${res.statusCode}）',
          );
        }
        final json = jsonDecode(utf8.decode(res.bodyBytes));
        if (json is! Map<String, dynamic>) {
          return (text: null, error: '百度识别响应异常');
        }
        final parsed = parseResult(json);
        if (parsed.error != null) return parsed;
        if (parsed.text != null) parts.add(parsed.text!);
      }

      final text = parts.join(' ').trim();
      if (text.isEmpty) return (text: null, error: '没有识别到内容，请再试一次');
      return (text: text, error: null);
    } on Exception catch (e) {
      return (text: null, error: '百度识别请求异常：$e');
    } finally {
      httpClient.close();
    }
  }
}
