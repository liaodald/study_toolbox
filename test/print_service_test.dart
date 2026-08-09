import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:study_toolbox/data/study_data.dart';
import 'package:study_toolbox/services/print_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PrintService.buildPdfBytes', () {
    test('组词内容生成合法 PDF', () async {
      final bytes = await PrintService.buildPdfBytes(
        PrintContent(
          title: '「学」组词练习',
          subtitle: '水平：小学',
          items: const [
            PrintItem(main: '学习', note: 'xué xí'),
            PrintItem(main: '学生', note: 'xué shēng'),
          ],
        ),
      );
      expect(bytes, isA<Uint8List>());
      expect(bytes.length, greaterThan(1000));
      final header = String.fromCharCodes(bytes.sublist(0, 5));
      expect(header, '%PDF-');
    });

    test('造句内容生成合法 PDF', () async {
      final bytes = await PrintService.buildPdfBytes(
        PrintContent(
          title: '用「坚持」造句',
          subtitle: '水平：小学　目标字数：约 30 字',
          items: const [
            PrintItem(main: '我每天坚持学习。', note: '字数：8'),
          ],
        ),
      );
      expect(bytes.length, greaterThan(1000));
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
    });

    test('StudyData 供打印使用的方法仍可用', () {
      expect(StudyData.pinyinOf('学习'), isNotEmpty);
      expect(StudyData.charCount('我每天坚持学习。'), 8);
    });
  });
}
