import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../config/asr_config.dart';
import 'baidu_asr.dart';
import 'iflytek_asr.dart';

enum AsrEngine { xunfei, baidu }

extension AsrEngineLabel on AsrEngine {
  String get label => switch (this) {
    AsrEngine.xunfei => '讯飞',
    AsrEngine.baidu => '百度',
  };
}

class SpeechResult {
  final bool success;
  final String? text;
  final String? error;

  const SpeechResult({required this.success, this.text, this.error});
}

class BeishuSpeech {
  static const MethodChannel _channel = MethodChannel('study_toolbox/speech');

  /// 按「AI 设置」中选择的语音识别模型执行：
  /// 系统语音识别走系统对话框；讯飞/百度需已配置凭据，否则返回配置提示。
  static Future<SpeechResult> recognize({
    String prompt = '请开始背诵',
    BuildContext? context,
  }) async {
    final asr = await AsrConfig.load();
    if (context != null && !context.mounted) {
      return const SpeechResult(success: false, error: '页面已关闭，请再试一次');
    }
    switch (asr.activeModel) {
      case AsrModel.system:
        return _systemRecognize(prompt);
      case AsrModel.xunfei:
        if (asr.isConfigured && context != null) {
          return _onlineRecognize(
            prompt: prompt,
            context: context,
            asr: asr,
            engine: AsrEngine.xunfei,
          );
        }
        return const SpeechResult(
          success: false,
          error: '尚未配置讯飞语音识别，请到「AI 设置 → 语音识别模型」填写 AppID、APIKey、APISecret',
        );
      case AsrModel.baidu:
        if (asr.isBaiduConfigured && context != null) {
          return _onlineRecognize(
            prompt: prompt,
            context: context,
            asr: asr,
            engine: AsrEngine.baidu,
          );
        }
        return const SpeechResult(
          success: false,
          error: '尚未配置百度语音识别，请到「AI 设置 → 语音识别模型」填写 API Key、Secret Key',
        );
    }
  }

  static Future<SpeechResult> _systemRecognize(String prompt) async {
    try {
      final text = await _channel.invokeMethod<String>('recognize', {
        'prompt': prompt,
      });
      if (text == null || text.trim().isEmpty) {
        return const SpeechResult(
          success: false,
          error: '没有识别到内容，请再试一次',
        );
      }
      return SpeechResult(success: true, text: text.trim());
    } on PlatformException catch (e) {
      return SpeechResult(
        success: false,
        error: _friendlySystemError(e.code, e.message),
      );
    } on MissingPluginException {
      return const SpeechResult(
        success: false,
        error: '当前平台暂不支持语音识别（仅 Android 支持）',
      );
    }
  }

  static String _friendlySystemError(String code, String? message) {
    switch (code) {
      case 'speech_cancelled':
        return '语音识别已取消';
      case 'speech_no_result':
        return message ?? '没有识别到内容，请再试一次';
      case 'speech_not_supported':
        return message ?? '当前设备不支持语音识别，请检查系统语音服务是否可用';
      default:
        return message ?? '语音识别失败，请再试一次';
    }
  }

  static Future<SpeechResult> _onlineRecognize({
    required String prompt,
    required BuildContext context,
    required AsrSettings asr,
    required AsrEngine engine,
  }) async {
    final recorder = AudioRecorder();
    if (!await recorder.hasPermission()) {
      return const SpeechResult(
        success: false,
        error: '没有麦克风权限，请到系统设置中允许「学习工具箱」使用麦克风',
      );
    }
    if (!context.mounted) {
      return const SpeechResult(success: false, error: '语音识别已取消');
    }
    final result = await showDialog<SpeechResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _RecordDialog(prompt: prompt, recorder: recorder, asr: asr, engine: engine),
    );
    return result ?? const SpeechResult(success: false, error: '语音识别已取消');
  }
}

class _RecordDialog extends StatefulWidget {
  const _RecordDialog({
    required this.prompt,
    required this.recorder,
    required this.asr,
    required this.engine,
  });

  final String prompt;
  final AudioRecorder recorder;
  final AsrSettings asr;
  final AsrEngine engine;

  @override
  State<_RecordDialog> createState() => _RecordDialogState();
}

class _RecordDialogState extends State<_RecordDialog> {
  final BytesBuilder _pcmBuilder = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _subscription;
  Timer? _timer;
  int _seconds = 0;
  bool _transcribing = false;
  String? _startError;

  @override
  void initState() {
    super.initState();
    _startRecording();
  }

  Future<void> _startRecording() async {
    try {
      final stream = await widget.recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
        ),
      );
      _subscription = stream.listen((chunk) => _pcmBuilder.add(chunk));
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _seconds++);
      });
    } catch (e) {
      if (mounted) setState(() => _startError = '无法开始录音：$e');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _subscription?.cancel();
    widget.recorder.dispose();
    super.dispose();
  }

  Future<void> _stopAndTranscribe() async {
    setState(() => _transcribing = true);
    _timer?.cancel();
    _subscription?.cancel();
    final pcm = _pcmBuilder.takeBytes();
    try {
      await widget.recorder.stop();
    } catch (_) {}
    final result = await switch (widget.engine) {
      AsrEngine.xunfei => IflytekAsr.transcribe(
          appId: widget.asr.xunfeiConfig?['appId'] ?? '',
          apiKey: widget.asr.xunfeiConfig?['apiKey'] ?? '',
          apiSecret: widget.asr.xunfeiConfig?['apiSecret'] ?? '',
          pcm: pcm,
        ),
      AsrEngine.baidu => BaiduAsr.transcribe(
          apiKey: widget.asr.baiduConfig?['apiKey'] ?? '',
          secretKey: widget.asr.baiduConfig?['secretKey'] ?? '',
          pcm: pcm,
        ),
    };
    if (!mounted) return;
    if (result.error != null) {
      Navigator.of(context).pop(
        SpeechResult(success: false, error: result.error),
      );
    } else {
      Navigator.of(context).pop(
        SpeechResult(success: true, text: result.text),
      );
    }
  }

  String get _elapsed {
    final m = (_seconds ~/ 60).toString().padLeft(2, '0');
    final s = (_seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('语音背诵'),
      content: SizedBox(
        width: double.maxFinite,
        child: _startError != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _startError!,
                    style: const TextStyle(color: Colors.red),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(
                        const SpeechResult(success: false, error: '无法开始录音'),
                      ),
                      child: const Text('确定'),
                    ),
                  ),
                ],
              )
            : _transcribing
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text('正在通过${widget.engine.label}识别，请稍候…'),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.mic, size: 48, color: Colors.red),
                      const SizedBox(height: 12),
                      Text(widget.prompt, textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      Text(
                        '${widget.engine.label}语音识别',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _elapsed,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _stopAndTranscribe,
                        icon: const Icon(Icons.stop),
                        label: const Text('停止并识别'),
                      ),
                    ],
                  ),
      ),
    );
  }
}
