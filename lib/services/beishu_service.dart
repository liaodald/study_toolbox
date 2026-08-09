import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:lpinyin/lpinyin.dart';

import '../data/beishu_data.dart';

class BeishuService {
  const BeishuService._();

  /// 字符数乘积超过该值（约 500×500）时，匹配度改到后台 isolate 计算。
  static const int _inlineOpsThreshold = 250000;

  static final RegExp _punct = RegExp(
    r'[\s\p{P}\p{Z}]',
    unicode: true,
  );

  /// 去掉空白、标点、换行，统一为纯文字序列。
  static String normalizeText(String text) {
    return text.replaceAll(_punct, '');
  }

  /// 字符级 LCS 匹配度：识别文本与原文在顺序上吻合的字符占原文的比例（0-100）。
  /// 返回 double 并保留 1 位小数。
  static double matchPercent(String original, String spoken) {
    final a = normalizeText(original);
    final b = normalizeText(spoken);
    if (a.isEmpty) return 0;
    if (b.isEmpty) return 0;
    return _percentFromLcs(a, b);
  }

  /// 长文本场景下的异步版本：规模较大时在后台 isolate 计算，避免阻塞 UI。
  static Future<double> matchPercentAsync(
    String original,
    String spoken,
  ) async {
    final a = normalizeText(original);
    final b = normalizeText(spoken);
    if (a.isEmpty) return 0;
    if (b.isEmpty) return 0;
    if (a.length * b.length <= _inlineOpsThreshold) {
      return _percentFromLcs(a, b);
    }
    return compute(_percentComputer, (a, b));
  }

  static double _percentComputer((String, String) args) {
    return _percentFromLcs(args.$1, args.$2);
  }

  static double _percentFromLcs(String original, String spoken) {
    final lcs = _lcsLength(original, spoken);
    return ((lcs / original.length) * 10000).roundToDouble() / 100;
  }

  /// 单字的无调拼音；非汉字或无法转拼音时返回空串（仅对汉字启用同音匹配）。
  static String _pinyinOfChar(String ch) {
    if (!ChineseHelper.isChinese(ch)) return '';
    try {
      return PinyinHelper.getPinyin(ch, format: PinyinFormat.WITHOUT_TONE);
    } on Exception {
      return '';
    }
  }

  /// 逐字生成拼音数组，与字符串下标一一对应。
  static List<String> _pinyinList(String s) {
    final list = List<String>.filled(s.length, '');
    for (var i = 0; i < s.length; i++) {
      list[i] = _pinyinOfChar(s[i]);
    }
    return list;
  }

  /// 将识别文本中的同音字替换为原文对应字，供 AI 点评使用，
  /// 避免 AI 把「音同字不同」的识别差异误判为背错。
  /// 非同音的真实错字保持不变，AI 仍能指出；标点等原样保留。
  /// 文本规模过大时放弃对齐，直接返回原识别文本。
  static String alignSpokenToOriginal(String original, String spoken) {
    final a = original;
    final b = spoken;
    if (a.isEmpty || b.isEmpty) return spoken;
    if (a.length * b.length > _inlineOpsThreshold) return spoken;

    final pa = _pinyinList(a);
    final pb = _pinyinList(b);
    final m = a.length;
    final n = b.length;

    final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
    for (var i = 1; i <= m; i++) {
      for (var j = 1; j <= n; j++) {
        if (_charEqual(a, pa, i - 1, b, pb, j - 1)) {
          dp[i][j] = dp[i - 1][j - 1] + 1;
        } else {
          dp[i][j] = math.max(dp[i - 1][j], dp[i][j - 1]);
        }
      }
    }

    final replacements = <int, String>{};
    var i = m;
    var j = n;
    while (i > 0 && j > 0) {
      if (_charEqual(a, pa, i - 1, b, pb, j - 1)) {
        final ai = a[i - 1];
        final bj = b[j - 1];
        if (ai != bj) replacements[j - 1] = ai;
        i--;
        j--;
      } else if (dp[i - 1][j] >= dp[i][j - 1]) {
        i--;
      } else {
        j--;
      }
    }

    if (replacements.isEmpty) return spoken;
    final chars = spoken.split('');
    replacements.forEach((index, ch) => chars[index] = ch);
    return chars.join();
  }

  static bool _charEqual(
    String a,
    List<String> pa,
    int i,
    String b,
    List<String> pb,
    int j,
  ) {
    return a.codeUnitAt(i) == b.codeUnitAt(j) ||
        (pa[i].isNotEmpty && pa[i] == pb[j]);
  }

  /// 字符级 LCS：字相同，或两个汉字拼音相同（音同字不同，忽略声调）即视为命中。
  static int _lcsLength(String a, String b) {
    if (a.length > b.length) {
      final t = a;
      a = b;
      b = t;
    }
    final pa = _pinyinList(a);
    final pb = _pinyinList(b);
    final m = a.length;
    final n = b.length;
    if (m == 0 || n == 0) return 0;
    final prev = List<int>.filled(n + 1, 0);
    final curr = List<int>.filled(n + 1, 0);
    for (var i = 1; i <= m; i++) {
      for (var j = 1; j <= n; j++) {
        if (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ||
            (pa[i - 1].isNotEmpty && pa[i - 1] == pb[j - 1])) {
          curr[j] = prev[j - 1] + 1;
        } else {
          curr[j] = math.max(prev[j], curr[j - 1]);
        }
      }
      for (var j = 0; j <= n; j++) {
        prev[j] = curr[j];
      }
    }
    return curr[n];
  }

  static String gradeFor(double percent, GradeConfig config) {
    if (percent >= config.excellent) return '优秀';
    if (percent >= config.good) return '良好';
    if (percent >= config.medium) return '中等';
    return '不合格';
  }
}
