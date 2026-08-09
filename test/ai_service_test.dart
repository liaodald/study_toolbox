import 'package:flutter_test/flutter_test.dart';

import 'package:study_toolbox/data/study_data.dart';
import 'package:study_toolbox/services/ai_service.dart';

void main() {
  group('parseContent 组词模式', () {
    test('按行解析词语', () {
      final items = AiService.parseContent('学习\n学生\n学校', asWords: true);
      expect(items, ['学习', '学生', '学校']);
    });

    test('解析带编号的行', () {
      final items = AiService.parseContent('1. 学习\n2. 学生\n3. 学校', asWords: true);
      expect(items, ['学习', '学生', '学校']);
    });

    test('解析顿号分隔的词语', () {
      final items = AiService.parseContent('学习、学生、学校', asWords: true);
      expect(items, ['学习', '学生', '学校']);
    });

    test('去除引号和多余符号并去重', () {
      final items = AiService.parseContent('「学习」\n- 学生\n• 学校\n学习', asWords: true);
      expect(items, ['学习', '学生', '学校']);
    });

    test('空内容返回空列表', () {
      expect(AiService.parseContent('', asWords: true), isEmpty);
      expect(AiService.parseContent('   \n  ', asWords: true), isEmpty);
    });
  });

  group('parseContent 造句模式', () {
    test('保留逗号并切分句子', () {
      final items = AiService.parseContent(
        '我今天认真学习语文，感到很开心。明天我要学习数学。',
      );
      expect(items, [
        '我今天认真学习语文，感到很开心。',
        '明天我要学习数学。',
      ]);
    });

    test('每行一句的返回', () {
      final items = AiService.parseContent(
        '每天放学后，我都要认真学习。\n读书能增长知识，我喜欢学习。',
      );
      expect(items, [
        '每天放学后，我都要认真学习。',
        '读书能增长知识，我喜欢学习。',
      ]);
    });
  });

  group('charCount', () {
    test('按 Unicode 码点统计字数', () {
      expect(StudyData.charCount('学习'), 2);
      expect(StudyData.charCount('我认真学习扶贫。'), 8);
    });
  });
}
