import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum ApiStyle { openai, anthropic }

class ApiProfile {
  const ApiProfile({
    required this.name,
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    required this.style,
  });

  final String name;
  final String baseUrl;
  final String apiKey;
  final String model;
  final ApiStyle style;

  ApiProfile copyWith({
    String? name,
    String? baseUrl,
    String? apiKey,
    String? model,
    ApiStyle? style,
  }) {
    return ApiProfile(
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      style: style ?? this.style,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        'style': style == ApiStyle.anthropic ? 'anthropic' : 'openai',
      };

  factory ApiProfile.fromJson(Map<String, dynamic> json) => ApiProfile(
        name: json['name'] as String? ?? '',
        baseUrl: json['baseUrl'] as String? ?? '',
        apiKey: json['apiKey'] as String? ?? '',
        model: json['model'] as String? ?? '',
        style: json['style'] == 'anthropic'
            ? ApiStyle.anthropic
            : ApiStyle.openai,
      );
}

class ApiConfig {
  static const String defaultBaseUrl = 'https://open.bigmodel.cn/api/anthropic';
  // 请通过「AI 设置」页面或导入模板填入你的 API Key；密钥不会出现在源码中。
  static const String defaultApiKey = '';
  static const String defaultModel = 'GLM-4.7-Flash';
  static const ApiStyle defaultStyle = ApiStyle.anthropic;
  static const String defaultProfileName = '默认（智谱 GLM）';

  static String baseUrl = defaultBaseUrl;
  static String apiKey = defaultApiKey;
  static String model = defaultModel;
  static ApiStyle style = defaultStyle;

  static List<ApiProfile> profiles = [];
  static int activeIndex = 0;

  static const int _kVersion = 3;
  static const String _kVersionKey = 'ai_config_version';
  static const String _kProfiles = 'ai_profiles';
  static const String _kActive = 'ai_active';

  static ApiProfile get activeProfile {
    if (profiles.isEmpty) _initDefaults();
    return profiles[activeIndex];
  }

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getInt(_kVersionKey) != _kVersion) {
      await _clearLegacy(prefs);
      _initDefaults();
      await _persist(prefs);
      return;
    }
    final raw = prefs.getString(_kProfiles);
    if (raw == null || raw.isEmpty) {
      _initDefaults();
      await _persist(prefs);
      return;
    }
    try {
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => ApiProfile.fromJson(e as Map<String, dynamic>))
          .toList();
      if (list.isEmpty) {
        _initDefaults();
        await _persist(prefs);
        return;
      }
      profiles = list;
      final activeName = prefs.getString(_kActive);
      activeIndex = activeName == null
          ? 0
          : profiles.indexWhere((p) => p.name == activeName);
      if (activeIndex < 0) activeIndex = 0;
      _apply(activeProfile);
    } catch (_) {
      _initDefaults();
      await _persist(prefs);
    }
  }

  static void _initDefaults() {
    profiles = [
      ApiProfile(
        name: defaultProfileName,
        baseUrl: defaultBaseUrl,
        apiKey: defaultApiKey,
        model: defaultModel,
        style: defaultStyle,
      ),
    ];
    activeIndex = 0;
    _apply(activeProfile);
  }

  static void _apply(ApiProfile p) {
    baseUrl = p.baseUrl;
    apiKey = p.apiKey;
    model = p.model;
    style = p.style;
  }

  static Future<void> saveProfile(ApiProfile profile) async {
    final idx = profiles.indexWhere((p) => p.name == profile.name);
    if (idx >= 0) {
      profiles[idx] = profile;
      activeIndex = idx;
    } else {
      profiles.add(profile);
      activeIndex = profiles.length - 1;
    }
    _apply(activeProfile);
    await _persist(await SharedPreferences.getInstance());
  }

  static Future<void> activateProfile(int index) async {
    if (index < 0 || index >= profiles.length) return;
    activeIndex = index;
    _apply(activeProfile);
    await _persist(await SharedPreferences.getInstance());
  }

  static Future<void> deleteProfile(int index) async {
    if (profiles.length <= 1 || index < 0 || index >= profiles.length) return;
    profiles.removeAt(index);
    if (activeIndex >= profiles.length) activeIndex = profiles.length - 1;
    if (index < activeIndex) activeIndex -= 1;
    _apply(activeProfile);
    await _persist(await SharedPreferences.getInstance());
  }

  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await _clearLegacy(prefs);
    _initDefaults();
    await _persist(prefs);
  }

  static Map<String, dynamic> exportData() => {
        'profiles': [for (final p in profiles) p.toJson()],
        'active': activeProfile.name,
      };

  static Future<void> importData(Map<String, dynamic> data) async {
    final rawList = data['profiles'];
    if (rawList is! List || rawList.isEmpty) {
      throw const FormatException('导入内容缺少有效的接口模板');
    }
    final list = rawList
        .whereType<Map<String, dynamic>>()
        .map(ApiProfile.fromJson)
        .toList();
    if (list.isEmpty) {
      throw const FormatException('导入内容缺少有效的接口模板');
    }
    profiles = list;
    final active = data['active'] as String?;
    activeIndex = active == null
        ? 0
        : profiles.indexWhere((p) => p.name == active);
    if (activeIndex < 0) activeIndex = 0;
    _apply(activeProfile);
    await _persist(await SharedPreferences.getInstance());
  }

  static Future<void> _persist(SharedPreferences prefs) async {
    await prefs.setInt(_kVersionKey, _kVersion);
    await prefs.setString(
      _kProfiles,
      jsonEncode(profiles.map((p) => p.toJson()).toList()),
    );
    await prefs.setString(_kActive, activeProfile.name);
  }

  static Future<void> _clearLegacy(SharedPreferences prefs) async {
    await prefs.remove(_kVersionKey);
    await prefs.remove(_kProfiles);
    await prefs.remove(_kActive);
    await prefs.remove('ai_base_url');
    await prefs.remove('ai_api_key');
    await prefs.remove('ai_model');
    await prefs.remove('ai_style');
  }
}
