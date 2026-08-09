import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:study_toolbox/services/asr_utils.dart';

void main() {
  group('splitPcmByDuration', () {
    test('空音频返回空列表', () {
      expect(splitPcmByDuration(Uint8List(0)), isEmpty);
    });

    test('音频不足上限时返回单段', () {
      final pcm = Uint8List(kAsrBytesPerSecond * 10);
      final segments = splitPcmByDuration(pcm, maxSeconds: 55);
      expect(segments.length, 1);
      expect(segments.single.lengthInBytes, kAsrBytesPerSecond * 10);
    });

    test('音频超过上限按 55 秒切段', () {
      final pcm = Uint8List(kAsrBytesPerSecond * 120);
      final segments = splitPcmByDuration(pcm, maxSeconds: 55);
      expect(segments.length, 3);
      expect(segments[0].lengthInBytes, kAsrBytesPerSecond * 55);
      expect(segments[1].lengthInBytes, kAsrBytesPerSecond * 55);
      expect(segments[2].lengthInBytes, kAsrBytesPerSecond * 10);
    });

    test('自定义 maxSeconds 生效', () {
      final pcm = Uint8List(kAsrBytesPerSecond * 100);
      final segments = splitPcmByDuration(pcm, maxSeconds: 30);
      expect(segments.length, 4);
    });
  });
}
