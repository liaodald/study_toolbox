import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum AsrModel { system, xunfei, baidu }

extension AsrModelLabel on AsrModel {
  String get label => switch (this) {
        AsrModel.system => '系统语音识别',
        AsrModel.xunfei => '讯飞',
        AsrModel.baidu => '百度',
      };
}

/// 语音识别模型配置。
///
/// [models] 以模型名为 key，便于后续按模型拓展（如再新增「谷歌」等引擎只需
/// 增加一个条目），每个模型的字段列表由自身定义。
class AsrSettings {
  const AsrSettings({
    this.activeModel = AsrModel.system,
    this.models = const {},
  });

  final AsrModel activeModel;

  /// key：模型名（xunfei / baidu …），value：该模型字段配置（field → value）。
  final Map<String, Map<String, String>> models;

  static const String xunfei = 'xunfei';
  static const String baidu = 'baidu';

  static const List<String> xunfeiFields = ['appId', 'apiKey', 'apiSecret'];
  static const List<String> baiduFields = ['apiKey', 'secretKey'];

  Map<String, String>? get xunfeiConfig => models[xunfei];
  Map<String, String>? get baiduConfig => models[baidu];

  bool get isConfigured {
    final c = xunfeiConfig;
    if (c == null) return false;
    return c['appId']?.trim().isNotEmpty == true &&
        c['apiKey']?.trim().isNotEmpty == true &&
        c['apiSecret']?.trim().isNotEmpty == true;
  }

  bool get isBaiduConfigured {
    final c = baiduConfig;
    if (c == null) return false;
    return c['apiKey']?.trim().isNotEmpty == true &&
        c['secretKey']?.trim().isNotEmpty == true;
  }

  AsrSettings copyWith({
    AsrModel? activeModel,
    Map<String, Map<String, String>>? models,
  }) {
    return AsrSettings(
      activeModel: activeModel ?? this.activeModel,
      models: models ?? this.models,
    );
  }

  Map<String, dynamic> toJson() => {
        'active': activeModel.name,
        'models': models,
      };

  factory AsrSettings.fromJson(Map<String, dynamic> json) {
    final rawModels = json['models'];
    final models = <String, Map<String, String>>{};
    if (rawModels is Map) {
      rawModels.forEach((key, value) {
        if (value is Map) {
          models[key.toString()] = {
            for (final entry in value.entries)
              entry.key.toString(): entry.value?.toString() ?? '',
          };
        }
      });
    }
    final active = AsrModel.values.firstWhere(
      (m) => m.name == json['active'],
      orElse: () => AsrModel.system,
    );
    return AsrSettings(activeModel: active, models: models);
  }
}

class AsrConfig {
  static const String _kActive = 'asr_active_model';
  static const String _kModels = 'asr_models';

  // 旧版本平铺键，用于数据迁移。
  static const String _kLegacyEngine = 'asr_engine';
  static const String _kAppId = 'asr_app_id';
  static const String _kApiKey = 'asr_api_key';
  static const String _kApiSecret = 'asr_api_secret';
  static const String _kBaiduApiKey = 'asr_baidu_api_key';
  static const String _kBaiduSecretKey = 'asr_baidu_secret_key';

  static Future<AsrSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kModels);
    if (raw == null || raw.isEmpty) {
      final migrated = _migrateFromLegacy(prefs);
      await save(migrated);
      return migrated;
    }
    try {
      return AsrSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      final migrated = _migrateFromLegacy(prefs);
      await save(migrated);
      return migrated;
    }
  }

  static AsrSettings _migrateFromLegacy(SharedPreferences prefs) {
    final appId = prefs.getString(_kAppId) ?? '';
    final apiKey = prefs.getString(_kApiKey) ?? '';
    final apiSecret = prefs.getString(_kApiSecret) ?? '';
    final baiduApiKey = prefs.getString(_kBaiduApiKey) ?? '';
    final baiduSecretKey = prefs.getString(_kBaiduSecretKey) ?? '';

    final hasXunfei = appId.trim().isNotEmpty &&
        apiKey.trim().isNotEmpty &&
        apiSecret.trim().isNotEmpty;
    final hasBaidu = baiduApiKey.trim().isNotEmpty &&
        baiduSecretKey.trim().isNotEmpty;

    final models = <String, Map<String, String>>{};
    if (hasXunfei) {
      models[AsrSettings.xunfei] = {
        'appId': appId,
        'apiKey': apiKey,
        'apiSecret': apiSecret,
      };
    }
    if (hasBaidu) {
      models[AsrSettings.baidu] = {
        'apiKey': baiduApiKey,
        'secretKey': baiduSecretKey,
      };
    }

    var active = AsrModel.system;
    final engineStr = prefs.getString(_kLegacyEngine);
    if (engineStr != null) {
      active = AsrModel.values.firstWhere(
        (m) => m.name == engineStr,
        orElse: () => AsrModel.system,
      );
    } else {
      active = hasXunfei
          ? AsrModel.xunfei
          : hasBaidu
              ? AsrModel.baidu
              : AsrModel.system;
    }
    return AsrSettings(activeModel: active, models: models);
  }

  static Future<void> save(AsrSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kActive, settings.activeModel.name);
    await prefs.setString(_kModels, jsonEncode(settings.toJson()));
  }

  static Future<void> importData(Map<String, dynamic> json) async {
    final settings = AsrSettings.fromJson(json);
    await save(settings);
  }
}
