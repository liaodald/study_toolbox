import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart' as pwdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../data/study_data.dart';

class PrintContent {
  final String title;
  final String subtitle;
  final List<PrintItem> items;

  const PrintContent({
    required this.title,
    required this.subtitle,
    required this.items,
  });
}

class PrintItem {
  final String main;
  final String? note;

  const PrintItem({required this.main, this.note});
}

class PrintService {
  static pw.Font? _font;

  static Future<pw.Font> _loadFont() async {
    if (_font != null) return _font!;
    final data = await rootBundle.load('assets/fonts/simhei.ttf');
    _font = pw.Font.ttf(data);
    return _font!;
  }

  static Future<void> printZuCi({
    required String char,
    required StudyLevel level,
    required List<String> words,
  }) async {
    await _print(
      PrintContent(
        title: '「$char」组词练习',
        subtitle: '水平：${level.label}',
        items: [
          for (final word in words)
            PrintItem(
              main: word,
              note: StudyData.pinyinOf(word),
            ),
        ],
      ),
    );
  }

  static Future<void> printZaoJu({
    required String word,
    required StudyLevel level,
    required List<String> sentences,
    int? targetLen,
  }) async {
    await _print(
      PrintContent(
        title: '用「$word」造句',
        subtitle: targetLen == null
            ? '水平：${level.label}'
            : '水平：${level.label}　目标字数：约 $targetLen 字',
        items: [
          for (final sentence in sentences)
            PrintItem(
              main: sentence,
              note: '字数：${StudyData.charCount(sentence)}',
            ),
        ],
      ),
    );
  }

  static Future<void> _print(PrintContent content) async {
    await Printing.layoutPdf(
      name: content.title,
      onLayout: (_) async {
        return buildPdfBytes(content);
      },
    );
  }

  static Future<Uint8List> buildPdfBytes(PrintContent content) async {
    final font = await _loadFont();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: font,
        bold: font,
        italic: font,
        boldItalic: font,
      ),
    );
    pdf.addPage(
      pw.MultiPage(
        pageFormat: pwdf.PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => pw.Container(
          alignment: pw.Alignment.center,
          margin: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Text(
            '学习工具箱',
            style: pw.TextStyle(
              fontSize: 10,
              color: pwdf.PdfColors.grey,
            ),
          ),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 8),
          child: pw.Text(
            '第 ${context.pageNumber} 页 / 共 ${context.pagesCount} 页',
            style: pw.TextStyle(
              fontSize: 9,
              color: pwdf.PdfColors.grey,
            ),
          ),
        ),
        build: (context) => [
          pw.Text(
            content.title,
            style: pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            content.subtitle,
            style: pw.TextStyle(
              fontSize: 12,
              color: pwdf.PdfColors.grey,
            ),
          ),
          pw.Divider(height: 24, color: pwdf.PdfColors.grey),
          for (final item in content.items) _buildItem(item),
        ],
      ),
    );
    return pdf.save();
  }

  static pw.Widget _buildItem(PrintItem item) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 16),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            item.main,
            style: pw.TextStyle(fontSize: 16, height: 1.6),
          ),
          if (item.note != null) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              item.note!,
              style: pw.TextStyle(
                fontSize: 11,
                color: pwdf.PdfColors.grey,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
