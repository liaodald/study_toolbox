import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:study_toolbox/config/api_config.dart';
import 'package:study_toolbox/config/asr_config.dart';
import 'package:study_toolbox/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('首页显示组词造句入口', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    expect(find.text('组词造句'), findsOneWidget);
  });

  testWidgets('首页以网格展示全部四个功能入口', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('组词造句'), findsOneWidget);
    expect(find.text('背书助手'), findsOneWidget);
    expect(find.text('AI 对话'), findsOneWidget);
    expect(find.text('AI 设置'), findsOneWidget);
  });

  testWidgets('点击背书助手进入背书页', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('beishu_editing')), findsOneWidget);
    expect(find.text('粘贴剪贴板'), findsOneWidget);
    expect(find.text('导入文本文件'), findsOneWidget);
    expect(find.text('开始背书'), findsOneWidget);
  });

  testWidgets('手写输入课文可直接点击开始背书', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '床前明月光');
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(find.widgetWithText(
      FilledButton,
      '开始背书',
    ));
    expect(button.onPressed, isNotNull);

    await tester.tap(find.widgetWithText(FilledButton, '开始背书'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('beishu_reciting')), findsOneWidget);
  });

  testWidgets('组词造句页可选择水平并在组词标签显示拼音', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('组词造句'));
    await tester.pumpAndSettle();

    expect(find.text('水平：'), findsOneWidget);
    expect(find.text('小学'), findsOneWidget);
    expect(find.text('初中'), findsOneWidget);
    expect(find.text('高中'), findsOneWidget);

    await tester.tap(find.text('初中'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('zuci_char')), '思');
    await tester.tap(find.widgetWithText(FilledButton, '组词'));
    await tester.pumpAndSettle();

    expect(find.text('思考'), findsOneWidget);
    expect(find.text('sī kǎo'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '打印'), findsOneWidget);
  });

  testWidgets('造句标签可生成句子并显示字数', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('组词造句'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('造句'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('zaoju_word')), '学习');
    await tester.tap(find.text('生成句子'));
    await tester.pumpAndSettle();

    expect(find.textContaining('字数：'), findsWidgets);
    expect(find.widgetWithText(FilledButton, '打印句子'), findsOneWidget);
  });

  testWidgets('造句标签可调整句子个数', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('组词造句'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('造句'));
    await tester.pumpAndSettle();

    expect(find.text('句子个数'), findsOneWidget);
    expect(find.text('3 句'), findsOneWidget);
  });

  testWidgets('造句标签可开启限定字数', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('组词造句'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('造句'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('限定字数'));
    await tester.pumpAndSettle();

    expect(find.byType(Slider), findsNWidgets(2));
  });

  testWidgets('切换水平后输入框内容保留', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('组词造句'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('造句'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('zaoju_word')), '坚持');
    await tester.tap(find.text('初中'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byKey(const Key('zaoju_word')));
    expect(field.controller!.text, '坚持');
  });

  testWidgets('AI 设置可另存为新模板并切换', (WidgetTester tester) async {
    await ApiConfig.load();
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.ensureVisible(find.text('AI 设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI 设置'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_settings_page')), findsOneWidget);
    expect(find.textContaining('默认'), findsWidgets);

    await tester.tap(find.text('配置接口模板'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('api_config_page')), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('另存为新模板'),
      find.byKey(const Key('api_config_page')),
      const Offset(0, -100),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('另存为新模板'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '我的OpenAI',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, '保存'),
      ),
    );
    await tester.pumpAndSettle();

    expect(ApiConfig.profiles.length, 2);
    expect(ApiConfig.activeProfile.name, '我的OpenAI');

    await tester.ensureVisible(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    expect(find.text('我的OpenAI'), findsWidgets);

    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('默认（智谱 GLM）').last);
    await tester.pumpAndSettle();

    expect(ApiConfig.activeProfile.name, '默认（智谱 GLM）');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_settings_page')), findsOneWidget);
  });

  testWidgets('切换接口类型后保存并 reload 保持类型', (WidgetTester tester) async {
    await ApiConfig.load();
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.ensureVisible(find.text('AI 设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI 设置'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('配置接口模板'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('OpenAI 兼容'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.widgetWithText(FilledButton, '保存模板'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存模板'));
    await tester.pumpAndSettle();

    expect(ApiConfig.activeProfile.style, ApiStyle.openai);

    await ApiConfig.load();
    expect(ApiConfig.activeProfile.style, ApiStyle.openai);
  });

  testWidgets('切换类型模板再切回当前，保存后连接配置正确', (WidgetTester tester) async {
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
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.ensureVisible(find.text('AI 设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI 设置'));
    await tester.pumpAndSettle();

    // 进入二级页编辑模板
    await tester.tap(find.text('配置接口模板'));
    await tester.pumpAndSettle();

    // 切到 OpenAI 模板
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenAI模板').last);
    await tester.pumpAndSettle();
    expect(ApiConfig.activeProfile.style, ApiStyle.openai);

    // 切回默认模板
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('默认（智谱 GLM）').last);
    await tester.pumpAndSettle();
    expect(ApiConfig.activeProfile.name, '默认（智谱 GLM）');
    expect(ApiConfig.activeProfile.style, ApiStyle.anthropic);

    // 保存当前模板
    await tester.ensureVisible(find.widgetWithText(FilledButton, '保存模板'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存模板'));
    await tester.pumpAndSettle();

    expect(ApiConfig.activeProfile.name, '默认（智谱 GLM）');
    expect(ApiConfig.activeProfile.baseUrl, ApiConfig.defaultBaseUrl);
    expect(ApiConfig.activeProfile.style, ApiStyle.anthropic);
  });

  testWidgets('AI 设置可切换语音识别模型并进入子页配置', (WidgetTester tester) async {
    await ApiConfig.load();
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.ensureVisible(find.text('AI 设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI 设置'));
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.text('语音识别（背书助手）'),
      find.byKey(const Key('ai_settings_page')),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();

    expect(find.text('系统语音识别'), findsOneWidget);
    expect(find.text('讯飞'), findsOneWidget);
    expect(find.text('百度'), findsOneWidget);

    await tester.tap(find.text('讯飞'));
    await tester.pumpAndSettle();

    expect((await AsrConfig.load()).activeModel, AsrModel.xunfei);

    await tester.tap(find.text('配置语音模型'));
    await tester.pumpAndSettle();

    expect(find.text('语音模型配置'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, '讯飞 AppID'),
      'app123',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '讯飞 APIKey'),
      'key123',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '讯飞 APISecret'),
      'secret123',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存讯飞设置'));
    await tester.pumpAndSettle();

    final asr = await AsrConfig.load();
    expect(asr.xunfeiConfig?['appId'], 'app123');
    expect(asr.xunfeiConfig?['apiSecret'], 'secret123');
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('已配置讯飞凭据'), findsOneWidget);
  });

  testWidgets('AI 设置可导入配置', (WidgetTester tester) async {
    await ApiConfig.load();
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.ensureVisible(find.text('AI 设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI 设置'));
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.text('导入配置'),
      find.byKey(const Key('ai_settings_page')),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入配置'));
    await tester.pumpAndSettle();

    final json = jsonEncode({
      'app': 'study_toolbox',
      'version': 1,
      'api': {
        'profiles': [
          {
            'name': '导入模板',
            'baseUrl': 'https://import.com/v1',
            'apiKey': 'import-key',
            'model': 'import-model',
            'style': 'openai',
          },
        ],
        'active': '导入模板',
      },
      'asr': {
        'active': 'baidu',
        'models': {
          'baidu': {'apiKey': 'ibk', 'secretKey': 'ibs'},
        },
      },
    });

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      json,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, '导入'),
      ),
    );
    await tester.pumpAndSettle();

    expect(ApiConfig.activeProfile.name, '导入模板');
    final asr = await AsrConfig.load();
    expect(asr.activeModel, AsrModel.baidu);
    expect(asr.baiduConfig?['apiKey'], 'ibk');
  });
}
