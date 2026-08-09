import 'dart:typed_data';

/// 16kHz、16bit、单声道 PCM 每秒字节数。
const int kAsrBytesPerSecond = 16000 * 2;

/// 将 PCM 按最大时长切成若干段，每段不超过 [maxSeconds] 秒。
///
/// 讯飞与百度语音识别单次会话均限制在 60 秒内，故将超长背诵录音
/// 切成多段分别识别后再拼接。各段按字节边界切分，最后一段可能不足一整段。
List<Uint8List> splitPcmByDuration(
  Uint8List pcm, {
  int maxSeconds = 55,
}) {
  if (pcm.isEmpty) return const [];
  final maxBytes = maxSeconds * kAsrBytesPerSecond;
  if (pcm.lengthInBytes <= maxBytes) return [pcm];
  final segments = <Uint8List>[];
  for (var offset = 0; offset < pcm.lengthInBytes; offset += maxBytes) {
    final end = (offset + maxBytes).clamp(0, pcm.lengthInBytes);
    segments.add(Uint8List.sublistView(pcm, offset, end));
  }
  return segments;
}
