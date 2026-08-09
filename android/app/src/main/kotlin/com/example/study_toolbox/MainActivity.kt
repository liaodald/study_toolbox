package com.example.study_toolbox

import android.content.Intent
import android.os.Bundle
import android.speech.RecognizerIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "study_toolbox/speech"
        private const val REQUEST_SPEECH = 9001
    }

    private var pendingSpeechResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "recognize" -> {
                        val prompt = call.argument<String>("prompt") ?: "请开始背诵"
                        pendingSpeechResult = result
                        startSpeechRecognition(prompt)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startSpeechRecognition(prompt: String) {
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
            )
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, "zh-CN")
            putExtra(RecognizerIntent.EXTRA_PROMPT, prompt)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
        }
        try {
            startActivityForResult(intent, REQUEST_SPEECH)
        } catch (e: Exception) {
            pendingSpeechResult?.error(
                "speech_not_supported",
                "当前设备不支持语音识别或未安装语音服务",
                null,
            )
            pendingSpeechResult = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_SPEECH) return
        val result = pendingSpeechResult
        pendingSpeechResult = null
        if (result == null) return
        when {
            resultCode == RESULT_OK && data != null -> {
                val results = data
                    .getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                val text = results?.firstOrNull { !it.isBlank() }
                if (text != null) {
                    result.success(text)
                } else {
                    result.error("speech_no_result", "没有识别到内容，请再试一次", null)
                }
            }
            resultCode == RESULT_CANCELED -> {
                result.error("speech_cancelled", "语音识别已取消", null)
            }
            else -> {
                result.error("speech_failed", "语音识别失败，请再试一次", null)
            }
        }
    }
}
