import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:study_toolbox/data/beishu_data.dart';
import 'package:study_toolbox/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('点击文本库图标弹出文本库', (WidgetTester tester) async {
    await BeishuStorage.saveText(RecitationText(
      id: 't1',
      title: '静夜思',
      content: '床前明月光',
      createdAt: DateTime(2026, 1, 1),
    ));
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.folder_outlined));
    await tester.pumpAndSettle();

    expect(find.text('从文本库选择'), findsWidgets);
    expect(find.text('静夜思'), findsOneWidget);
  });

  testWidgets('文本库为空时点击仍弹出对话框', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.folder_outlined));
    await tester.pumpAndSettle();

    expect(find.text('从文本库选择'), findsWidgets);
    expect(find.textContaining('文本库为空'), findsOneWidget);
  });

  test('背书记录超过 10 条时自动删除最旧', () async {
    for (var i = 1; i <= 12; i++) {
      await BeishuStorage.saveRecord(RecitationRecord(
        id: 'r$i',
        textId: 't',
        textTitle: '课文$i',
        original: '原文$i',
        spoken: '原文$i',
        matchPercent: 100,
        grade: '优秀',
        aiComment: '',
        createdAt: DateTime(2026, 1, i),
      ));
    }
    final records = await BeishuStorage.loadRecords();
    expect(records.length, 10);
    expect(records.first.id, 'r12');
    expect(records.last.id, 'r3');
  });

  test('背书记录不足 10 条时不删除', () async {
    for (var i = 1; i <= 3; i++) {
      await BeishuStorage.saveRecord(RecitationRecord(
        id: 'r$i',
        textId: 't',
        textTitle: '课文$i',
        original: '原文$i',
        spoken: '原文$i',
        matchPercent: 100,
        grade: '优秀',
        aiComment: '',
        createdAt: DateTime(2026, 1, i),
      ));
    }
    final records = await BeishuStorage.loadRecords();
    expect(records.length, 3);
    expect(records.first.id, 'r3');
  });

  testWidgets('历史超过 4 条时显示滚动条', (WidgetTester tester) async {
    for (var i = 1; i <= 6; i++) {
      await BeishuStorage.saveRecord(RecitationRecord(
        id: 'r$i',
        textId: 't',
        textTitle: '课文$i',
        original: '原文$i',
        spoken: '原文$i',
        matchPercent: 100,
        grade: '优秀',
        aiComment: '',
        createdAt: DateTime(2026, 1, i),
      ));
    }
    await tester.pumpWidget(const StudyToolboxApp());
    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.history));
    await tester.pumpAndSettle();

    expect(find.text('背书历史'), findsOneWidget);
    expect(find.byType(Scrollbar), findsOneWidget);
  });

  testWidgets('历史不超过 4 条时不显示滚动条', (WidgetTester tester) async {
    for (var i = 1; i <= 3; i++) {
      await BeishuStorage.saveRecord(RecitationRecord(
        id: 'r$i',
        textId: 't',
        textTitle: '课文$i',
        original: '原文$i',
        spoken: '原文$i',
        matchPercent: 100,
        grade: '优秀',
        aiComment: '',
        createdAt: DateTime(2026, 1, i),
      ));
    }
    await tester.pumpWidget(const StudyToolboxApp());
    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.history));
    await tester.pumpAndSettle();

    expect(find.text('背书历史'), findsOneWidget);
    expect(find.byType(Scrollbar), findsNothing);
  });

  testWidgets('点击背书历史图标弹出历史', (WidgetTester tester) async {
    await BeishuStorage.saveRecord(RecitationRecord(
      id: 'r1',
      textId: 't1',
      textTitle: '静夜思',
      original: '床前明月光',
      spoken: '床前明月光',
      matchPercent: 95,
      grade: '优秀',
      aiComment: '不错',
      createdAt: DateTime(2026, 1, 1),
    ));
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.history));
    await tester.pumpAndSettle();

    expect(find.text('背书历史'), findsOneWidget);
    expect(find.text('静夜思'), findsOneWidget);
  });

  testWidgets('背书记录为空时点击仍弹出对话框', (WidgetTester tester) async {
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.history));
    await tester.pumpAndSettle();

    expect(find.text('背书历史'), findsOneWidget);
    expect(find.textContaining('还没有背书记录'), findsOneWidget);
  });

  testWidgets('文本库删除后重新加载', (WidgetTester tester) async {
    await BeishuStorage.saveText(RecitationText(
      id: 't1',
      title: '静夜思',
      content: '床前明月光',
      createdAt: DateTime(2026, 1, 1),
    ));
    await tester.pumpWidget(const StudyToolboxApp());

    await tester.tap(find.text('背书助手'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.folder_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.textContaining('确定从文本库删除'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(find.textContaining('文本库为空'), findsOneWidget);
  });
}
