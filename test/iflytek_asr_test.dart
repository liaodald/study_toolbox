import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:study_toolbox/services/asr_utils.dart';
import 'package:study_toolbox/services/iflytek_asr.dart';

void main() {
  test('formatRfc1123 输出标准日期格式', () {
    final dt = DateTime.utc(2019, 7, 10, 7, 35, 43);
    expect(IflytekAsr.formatRfc1123(dt), 'Wed, 10 Jul 2019 07:35:43 GMT');
  });

  test('buildAuthUrl 包含鉴权参数且 host 正确', () {
    final url = IflytekAsr.buildAuthUrl(
      apiKey: 'test_key',
      apiSecret: 'test_secret',
      now: DateTime.utc(2019, 7, 10, 7, 35, 43),
    );
    expect(url, startsWith('wss://iat-api.xfyun.cn/v2/iat?'));
    expect(url, contains('authorization='));
    expect(url, contains('host=iat-api.xfyun.cn'));
    final query = Uri.parse(url).queryParameters;
    expect(query['date'], 'Wed, 10 Jul 2019 07:35:43 GMT');
    expect(query['host'], 'iat-api.xfyun.cn');
    expect(query['authorization'], isNotNull);
  });

  test('parseResult 解析正常识别帧', () {
    final result = IflytekAsr.parseResult({
      'code': 0,
      'data': {
        'result': {
          'ws': [
            {'cw': [{'w': '你好'}]},
            {'cw': [{'w': '世界'}]},
          ],
        },
      },
    });
    expect(result.error, isNull);
    expect(result.text, '你好世界');
  });

  test('parseResult 空结果帧返回空', () {
    final result = IflytekAsr.parseResult({'code': 0, 'data': {}});
    expect(result.error, isNull);
    expect(result.text, isNull);
  });

  test('parseResult 错误帧返回错误信息', () {
    final result = IflytekAsr.parseResult({
      'code': 10120,
      'message': '权限错误',
      'sid': 'xxx',
    });
    expect(result.text, isNull);
    expect(result.error, contains('10120'));
  });

  test('splitPcmFrames 按固定大小切帧', () {
    final pcm = Uint8List(20000);
    final frames = IflytekAsr.splitPcmFrames(pcm, frameSize: 8000);
    expect(frames.length, 3);
    expect(frames[0].lengthInBytes, 8000);
    expect(frames[1].lengthInBytes, 8000);
    expect(frames[2].lengthInBytes, 4000);
  });

  test('每帧 base64 长度不超过 13000', () {
    final pcm = Uint8List(kAsrBytesPerSecond * IflytekAsr.kMaxSessionSeconds);
    final frames = IflytekAsr.splitPcmFrames(pcm);
    expect(frames.length, greaterThan(2));
    for (final frame in frames) {
      expect(base64Encode(frame).length, lessThanOrEqualTo(13000));
    }
  });

  test('帧大小为一帧音频(320B)的整数倍', () {
    expect(IflytekAsr.kFrameSize % 320, 0);
  });
}
