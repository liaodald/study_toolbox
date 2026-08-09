import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:study_toolbox/config/asr_config.dart';
import 'package:study_toolbox/data/beishu_data.dart';
import 'package:study_toolbox/services/beishu_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('normalizeText', () {
    test('去掉空白、标点和换行', () {
      expect(
        BeishuService.normalizeText('床前明月光，疑是地上霜。\n'),
        '床前明月光疑是地上霜',
      );
    });

    test('去掉中英文标点和引号', () {
      expect(
        BeishuService.normalizeText('“Hello, World!”你好，世界。'),
        'HelloWorld你好世界',
      );
    });

    test('空串返回空串', () {
      expect(BeishuService.normalizeText(''), '');
      expect(BeishuService.normalizeText('   ，。\n  '), '');
    });
  });

  group('matchPercent', () {
    test('完全一致为 100', () {
      expect(BeishuService.matchPercent('床前明月光', '床前明月光'), 100);
    });

    test('忽略标点差异仍为 100', () {
      expect(
        BeishuService.matchPercent('床前明月光，疑是地上霜。', '床前明月光疑是地上霜'),
        100,
      );
    });

    test('识别为空为0', () {
      expect(BeishuService.matchPercent('床前明月光', ''), 0);
    });

    test('原文为空为0', () {
      expect(BeishuService.matchPercent('', '床前明月光'), 0);
    });

    test('缺字按LCS 计算', () {
      // 原文 5 字，只背出前 3 字，匹配度约 60%
      expect(BeishuService.matchPercent('床前明月光', '床前明'), 60);
    });

    test('多字/错字不影响已正确背诵的部分', () {
      // 原文 5 字，背出 4 个正确字 + 2 个多余字
      expect(BeishuService.matchPercent('床前明月光', '床前明月光光的'), 100);
    });

    test('顺序错乱会降低匹配度', () {
      final percent = BeishuService.matchPercent('床前明月光', '光月明床前');
      expect(percent, lessThan(100));
      expect(percent, greaterThan(0));
    });

    test('同音字（音同字不同）视为正确', () {
      // 言 yán / 妍 yán
      expect(BeishuService.matchPercent('廖言希', '廖妍希'), 100);
    });

    test('忽略声调的同音字视为正确', () {
      // 好 hǎo / 号 hào：声调不同，忽略声调后同为 hao
      expect(BeishuService.matchPercent('号', '好'), 100);
    });

    test('非同音错字仍扣分', () {
      // 张 zhāng 与 言 yán 不同音
      expect(BeishuService.matchPercent('廖言希', '廖张希'), 66.67);
    });

    test('非汉字仍按字面匹配', () {
      expect(BeishuService.matchPercent('ABC', 'ABD'), 66.67);
    });

    test('大文本同音字在后台 isolate 中同样视为正确', () async {
      final original = List.filled(600, '好').join();
      final spoken = List.filled(600, '号').join();
      expect(await BeishuService.matchPercentAsync(original, spoken), 100);
    });
  });

  group('alignSpokenToOriginal', () {
    test('同音字替换为原文对应字', () {
      // 言 yán / 妍 yán
      expect(BeishuService.alignSpokenToOriginal('廖言希', '廖妍希'), '廖言希');
    });

    test('忽略声调的同音字也替换', () {
      // 号 hào / 好 hǎo
      expect(BeishuService.alignSpokenToOriginal('号角', '好角'), '号角');
    });

    test('非同音错字保持不变', () {
      // 张 zhāng ≠ 言 yán
      expect(BeishuService.alignSpokenToOriginal('廖言希', '廖张希'), '廖张希');
    });

    test('完全一致保持不变', () {
      expect(
        BeishuService.alignSpokenToOriginal('床前明月光', '床前明月光'),
        '床前明月光',
      );
    });

    test('保留标点差异', () {
      expect(
        BeishuService.alignSpokenToOriginal(
          '床前明月光，疑是地上霜。',
          '床前明月光疑是地上霜',
        ),
        '床前明月光疑是地上霜',
      );
    });

    test('空串返回原样', () {
      expect(BeishuService.alignSpokenToOriginal('', 'abc'), 'abc');
      expect(BeishuService.alignSpokenToOriginal('abc', ''), '');
    });
  });

  group('gradeFor', () {
    const config = GradeConfig(); // 优秀≥95 良好≥90 中等≥80

    test('优秀边界', () {
      expect(BeishuService.gradeFor(100, config), '优秀');
      expect(BeishuService.gradeFor(95, config), '优秀');
    });

    test('良好区间', () {
      expect(BeishuService.gradeFor(94.9, config), '良好');
      expect(BeishuService.gradeFor(90, config), '良好');
    });

    test('中等区间', () {
      expect(BeishuService.gradeFor(89.9, config), '中等');
      expect(BeishuService.gradeFor(80, config), '中等');
    });

    test('不合格', () {
      expect(BeishuService.gradeFor(79.9, config), '不合格');
      expect(BeishuService.gradeFor(0, config), '不合格');
    });

    test('自定义阈值生效', () {
      const custom = GradeConfig(excellent: 90, good: 75, medium: 60);
      expect(BeishuService.gradeFor(88, custom), '良好');
      expect(BeishuService.gradeFor(80, custom), '良好');
      expect(BeishuService.gradeFor(74, custom), '中等');
      expect(BeishuService.gradeFor(55, custom), '不合格');
    });
  });

  group('GradeConfig.validate', () {
    test('默认配置有效', () {
      expect(const GradeConfig().validate(), isTrue);
    });

    test('自定递减配置有效', () {
      expect(const GradeConfig(excellent: 90, good: 80, medium: 70).validate(), isTrue);
    });

    test('非递减配置无效', () {
      expect(const GradeConfig(excellent: 90, good: 95, medium: 80).validate(), isFalse);
      expect(const GradeConfig(excellent: 95, good: 90, medium: 90).validate(), isFalse);
    });

    test('超出范围无效', () {
      expect(const GradeConfig(excellent: 101, good: 90, medium: 80).validate(), isFalse);
      expect(const GradeConfig(excellent: 95, good: 90, medium: 0).validate(), isTrue);
    });
  });

  group('BeishuStorage', () {
    test('文本库保存与读取', () async {
      final text = RecitationText(
        id: '1',
        title: '《静夜思》',
        content: '床前明月光，疑是地上霜。',
        createdAt: _t0,
      );
      await BeishuStorage.saveText(text);
      final texts = await BeishuStorage.loadTexts();
      expect(texts, hasLength(1));
      expect(texts.first.title, '《静夜思》');
      expect(texts.first.content, '床前明月光，疑是地上霜。');
    });

    test('同名 id 覆盖更新', () async {
      await BeishuStorage.saveText(
        RecitationText(id: '1', title: '旧', content: 'a', createdAt: _t0),
      );
      await BeishuStorage.saveText(
        RecitationText(id: '1', title: '新', content: 'b', createdAt: _t0),
      );
      final texts = await BeishuStorage.loadTexts();
      expect(texts, hasLength(1));
      expect(texts.first.title, '新');
    });

    test('删除文本', () async {
      await BeishuStorage.saveText(
        RecitationText(id: '1', title: 'a', content: 'a', createdAt: _t0),
      );
      await BeishuStorage.deleteText('1');
      expect(await BeishuStorage.loadTexts(), isEmpty);
    });

    test('记录保存与读取', () async {
      await BeishuStorage.saveRecord(
        RecitationRecord(
          id: 'r1',
          textId: '1',
          textTitle: '《静夜思》',
          original: '床前明月光',
          spoken: '床前明月光',
          matchPercent: 100,
          grade: '优秀',
          aiComment: '很棒！',
          createdAt: _t0,
        ),
      );
      final records = await BeishuStorage.loadRecords();
      expect(records, hasLength(1));
      expect(records.first.grade, '优秀');
      expect(records.first.matchPercent, 100);
    });

    test('updateRecord 按 id 覆盖点评内容', () async {
      await BeishuStorage.saveRecord(
        RecitationRecord(
          id: 'r1',
          textId: '1',
          textTitle: '《静夜思》',
          original: '床前明月光',
          spoken: '床前明月光',
          matchPercent: 100,
          grade: '优秀',
          aiComment: '',
          createdAt: _t0,
        ),
      );
      await BeishuStorage.updateRecord(
        RecitationRecord(
          id: 'r1',
          textId: '1',
          textTitle: '《静夜思》',
          original: '床前明月光',
          spoken: '床前明月光',
          matchPercent: 100,
          grade: '优秀',
          aiComment: '全对，背得很好',
          createdAt: _t0,
        ),
      );
      final records = await BeishuStorage.loadRecords();
      expect(records, hasLength(1));
      expect(records.first.aiComment, '全对，背得很好');
    });

    test('updateRecord 不存在则插入', () async {
      await BeishuStorage.updateRecord(
        RecitationRecord(
          id: 'new',
          textId: '1',
          textTitle: 't',
          original: 'a',
          spoken: 'a',
          matchPercent: 100,
          grade: '优秀',
          aiComment: 'x',
          createdAt: _t0,
        ),
      );
      expect(await BeishuStorage.loadRecords(), hasLength(1));
    });

    test('等级配置保存与读取', () async {
      await BeishuStorage.saveGradeConfig(
        const GradeConfig(excellent: 90, good: 80, medium: 70),
      );
      final config = await BeishuStorage.loadGradeConfig();
      expect(config.excellent, 90);
      expect(config.good, 80);
      expect(config.medium, 70);
    });

    test('损坏数据回退默认', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('beishu_texts', '{bad json');
      await prefs.setString('beishu_records', '{bad json');
      expect(await BeishuStorage.loadTexts(), isEmpty);
      expect(await BeishuStorage.loadRecords(), isEmpty);
    });
  });

  group('AsrConfig 模型配置', () {
    test('默认模型为系统，保存后持久化', () async {
      var asr = await AsrConfig.load();
      expect(asr.activeModel, AsrModel.system);

      await AsrConfig.save(asr.copyWith(activeModel: AsrModel.baidu));
      asr = await AsrConfig.load();
      expect(asr.activeModel, AsrModel.baidu);
    });

    test('旧版本仅有讯飞凭据时迁移并推断为讯飞', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('asr_app_id', 'app');
      await prefs.setString('asr_api_key', 'key');
      await prefs.setString('asr_api_secret', 'secret');

      final asr = await AsrConfig.load();
      expect(asr.activeModel, AsrModel.xunfei);
      expect(asr.isConfigured, isTrue);
      expect(asr.xunfeiConfig?['appId'], 'app');
    });

    test('旧版本仅有百度凭据时迁移并推断为百度', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('asr_baidu_api_key', 'bk');
      await prefs.setString('asr_baidu_secret_key', 'bs');

      final asr = await AsrConfig.load();
      expect(asr.activeModel, AsrModel.baidu);
      expect(asr.isBaiduConfigured, isTrue);
    });

    test('AsrSettings 导出导入往返一致', () async {
      await AsrConfig.save(
        const AsrSettings(
          activeModel: AsrModel.xunfei,
          models: {
            'xunfei': {'appId': 'app', 'apiKey': 'key', 'apiSecret': 'secret'},
            'baidu': {'apiKey': 'bk', 'secretKey': 'bs'},
          },
        ),
      );
      final json = (await AsrConfig.load()).toJson();

      SharedPreferences.setMockInitialValues({});
      await AsrConfig.importData(json);

      final restored = await AsrConfig.load();
      expect(restored.activeModel, AsrModel.xunfei);
      expect(restored.xunfeiConfig?['appId'], 'app');
      expect(restored.baiduConfig?['secretKey'], 'bs');
    });
  });
}

final _t0 = DateTime.utc(2026, 1, 1);
