import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:study_toolbox/config/api_config.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ApiConfig style 持久化', () {
    test('保存 openai 类型后 reload 仍是 openai', () async {
      await ApiConfig.load();

      await ApiConfig.saveProfile(
        const ApiProfile(
          name: '测试',
          baseUrl: 'https://example.com/v1',
          apiKey: 'key',
          model: 'm',
          style: ApiStyle.openai,
        ),
      );

      expect(ApiConfig.style, ApiStyle.openai);

      await ApiConfig.load();

      expect(ApiConfig.activeProfile.name, '测试');
      expect(ApiConfig.activeProfile.style, ApiStyle.openai);
      expect(ApiConfig.style, ApiStyle.openai);
    });

    test('保存 anthropic 类型后 reload 正确', () async {
      await ApiConfig.load();

      await ApiConfig.saveProfile(
        const ApiProfile(
          name: '测试2',
          baseUrl: 'https://example.com/api/anthropic',
          apiKey: 'key',
          model: 'm',
          style: ApiStyle.anthropic,
        ),
      );

      await ApiConfig.load();
      expect(ApiConfig.activeProfile.style, ApiStyle.anthropic);
      expect(ApiConfig.style, ApiStyle.anthropic);
    });

    test('重名模板会互相覆盖且切换后保持各自内容', () async {
      await ApiConfig.load();

      await ApiConfig.saveProfile(
        const ApiProfile(
          name: '同名',
          baseUrl: 'https://a.com/v1',
          apiKey: 'ka',
          model: 'ma',
          style: ApiStyle.openai,
        ),
      );
      await ApiConfig.saveProfile(
        const ApiProfile(
          name: '同名',
          baseUrl: 'https://b.com/v1',
          apiKey: 'kb',
          model: 'mb',
          style: ApiStyle.anthropic,
        ),
      );

      // 默认模板 + 1 个同名模板（被第二次保存覆盖）
      expect(ApiConfig.profiles.length, 2);
      expect(ApiConfig.activeProfile.baseUrl, 'https://b.com/v1');
      expect(ApiConfig.activeProfile.style, ApiStyle.anthropic);
    });
  });

  group('ApiConfig 导出 / 导入', () {
    test('导出后导入到空设备恢复全部模板与当前项', () async {
      await ApiConfig.load();
      await ApiConfig.saveProfile(
        const ApiProfile(
          name: 'OpenAI模板',
          baseUrl: 'https://openai.com/v1',
          apiKey: 'openai-key',
          model: 'gpt',
          style: ApiStyle.openai,
        ),
      );
      await ApiConfig.activateProfile(0);

      final data = ApiConfig.exportData();
      expect((data['profiles'] as List).length, 2);
      expect(data['active'], '默认（智谱 GLM）');

      // 模拟另一台设备：清空后导入
      SharedPreferences.setMockInitialValues({});
      await ApiConfig.load();
      await ApiConfig.importData(data);

      expect(ApiConfig.profiles.length, 2);
      expect(ApiConfig.activeProfile.name, '默认（智谱 GLM）');
      expect(
        ApiConfig.profiles.firstWhere((p) => p.name == 'OpenAI模板').apiKey,
        'openai-key',
      );
    });

    test('导入缺少模板时报错', () async {
      await ApiConfig.load();
      expect(
        () => ApiConfig.importData(const {'profiles': <dynamic>[], 'active': 'x'}),
        throwsFormatException,
      );
    });
  });
}