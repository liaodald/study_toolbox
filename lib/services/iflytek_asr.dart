import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:web_socket_channel/io.dart';

import 'asr_utils.dart';

/// 科大讯飞语音听写（流式版）WebAPI 客户端。
///
/// 参考：https://www.xfyun.cn/doc/asr/voicedictation/API.html
/// 鉴权方式：HMAC-SHA256 签名后拼接到 wss 地址。
class IflytekAsr {
  static const String host = 'iat-api.xfyun.cn';
  static const String path = '/v2/iat';

  static const Duration _timeout = Duration(seconds: 30);

  /// 单帧上传的 PCM 字节数：8000B ≈ 250ms（10ms 一帧 = 320B，8000 为其整数倍）。
  static const int kFrameSize = 8000;

  /// 相邻帧发送间隔（讯飞建议 40ms，间隔过短可能导致识别有误）。
  static const Duration kFrameInterval = Duration(milliseconds: 40);

  /// 单次会话音频最长秒数（讯飞会话上限 60s，预留余量取 55s）。
  static const int kMaxSessionSeconds = 55;

  /// 构建带鉴权参数的 WebSocket 地址。
  static String buildAuthUrl({
    required String apiKey,
    required String apiSecret,
    DateTime? now,
  }) {
    final date = formatRfc1123((now ?? DateTime.now()).toUtc());
    final signatureOrigin = 'host: $host\ndate: $date\nGET $path HTTP/1.1';
    final signature = base64Encode(
      Hmac(sha256, utf8.encode(apiSecret))
          .convert(utf8.encode(signatureOrigin))
          .bytes,
    );
    final authorizationOrigin =
        'api_key="$apiKey", algorithm="hmac-sha256", headers="host date request-line", signature="$signature"';
    final authorization = base64Encode(utf8.encode(authorizationOrigin));
    final query = Uri(queryParameters: {
      'authorization': authorization,
      'date': date,
      'host': host,
    }).query;
    return 'wss://$host$path?$query';
  }

  /// 将 UTC 时间格式化为 RFC1123（如 `Wed, 10 Jul 2019 07:35:43 GMT`）。
  static String formatRfc1123(DateTime utc) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final wd = weekdays[utc.weekday - 1];
    final mon = months[utc.month - 1];
    final day = utc.day.toString().padLeft(2, '0');
    final h = utc.hour.toString().padLeft(2, '0');
    final m = utc.minute.toString().padLeft(2, '0');
    final s = utc.second.toString().padLeft(2, '0');
    return '$wd, $day $mon ${utc.year} $h:$m:$s GMT';
  }

  /// 解析一帧识别结果。返回 error 表示该帧报错；返回 text 表示该帧有内容；
  /// 两者均为 null 表示空帧，可继续等待后续帧。
  static ({String? text, String? error}) parseResult(
    Map<String, dynamic> json,
  ) {
    final code = json['code'];
    if (code is int && code != 0) {
      return (text: null, error: '识别失败（$code）：${json['message']}');
    }
    final data = json['data'];
    if (data is Map<String, dynamic>) {
      final result = data['result'];
      if (result is Map<String, dynamic>) {
        final ws = result['ws'];
        if (ws is List) {
          final buffer = StringBuffer();
          for (final item in ws) {
            if (item is Map<String, dynamic>) {
              final cw = item['cw'];
              if (cw is List && cw.isNotEmpty) {
                final best = cw.first;
                if (best is Map<String, dynamic>) {
                  final w = best['w'];
                  if (w is String) buffer.write(w);
                }
              }
            }
          }
          final text = buffer.toString().trim();
          if (text.isNotEmpty) return (text: text, error: null);
        }
      }
    }
    return (text: null, error: null);
  }

  /// 将 PCM 切成固定大小的帧，最后一帧可能不足一帧。
  static List<Uint8List> splitPcmFrames(
    Uint8List pcm, {
    int frameSize = kFrameSize,
  }) {
    final frames = <Uint8List>[];
    for (var offset = 0; offset < pcm.lengthInBytes; offset += frameSize) {
      final end = (offset + frameSize).clamp(0, pcm.lengthInBytes);
      frames.add(Uint8List.sublistView(pcm, offset, end));
    }
    return frames;
  }

  /// 将 PCM（16k、16bit、单声道）音频识别并返回文本。
  ///
  /// 按讯飞流式协议分帧上传（单帧 base64 不超过 2,000,000，官方建议不超过
  /// 13000B），超过 60 秒的背诵录音按 55 秒切段、逐段建会话识别后拼接。
  static Future<({String? text, String? error})> transcribe({
    required String appId,
    required String apiKey,
    required String apiSecret,
    required Uint8List pcm,
  }) async {
    final segments = splitPcmByDuration(pcm, maxSeconds: kMaxSessionSeconds);
    final parts = <String>[];
    for (final segment in segments) {
      final result = await _transcribeSegment(
        appId: appId,
        apiKey: apiKey,
        apiSecret: apiSecret,
        pcm: segment,
      );
      if (result.error != null) return (text: null, error: result.error);
      if (result.text != null && result.text!.isNotEmpty) parts.add(result.text!);
    }
    final text = parts.join(' ').trim();
    if (text.isEmpty) return (text: null, error: '没有识别到内容，请再试一次');
    return (text: text, error: null);
  }

  /// 对单段（≤55s）音频建立一次 WebSocket 会话并按帧流式上传。
  static Future<({String? text, String? error})> _transcribeSegment({
    required String appId,
    required String apiKey,
    required String apiSecret,
    required Uint8List pcm,
  }) async {
    final url = buildAuthUrl(apiKey: apiKey, apiSecret: apiSecret);
    final channel = IOWebSocketChannel.connect(url);
    final buffer = StringBuffer();
    String? error;

    try {
      final frames = splitPcmFrames(pcm);
      for (var i = 0; i < frames.length; i++) {
        final status = i == 0 ? 0 : (i == frames.length - 1 ? 2 : 1);
        final payload = <String, dynamic>{
          if (i == 0) ...{
            'common': {'app_id': appId},
            'business': {
              'language': 'zh_cn',
              'domain': 'iat',
              'accent': 'mandarin',
              'ptt': 1,
              'vad_eos': 10000,
            },
          },
          'data': {
            'status': status,
            'format': 'audio/L16;rate=16000',
            'encoding': 'raw',
            'audio': base64Encode(frames[i]),
          },
        };
        channel.sink.add(jsonEncode(payload));
        if (i < frames.length - 1) {
          await Future<void>.delayed(kFrameInterval);
        }
      }
      channel.sink.add(jsonEncode({'data': {'status': 2}}));

      await for (final raw in channel.stream.timeout(_timeout)) {
        if (raw is! String) continue;
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) continue;
        final parsed = parseResult(decoded);
        if (parsed.error != null) {
          error = parsed.error;
          break;
        }
        if (parsed.text != null) buffer.write(parsed.text);
        final data = decoded['data'];
        if (data is Map<String, dynamic> && data['status'] == 2) break;
      }
    } catch (e) {
      error = '识别请求异常：$e';
    } finally {
      await channel.sink.close();
    }

    final text = buffer.toString().trim();
    if (error != null) return (text: null, error: error);
    return (text: text, error: null);
  }
}
