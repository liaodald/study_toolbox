import 'dart:math';

import 'package:flutter/material.dart';

import '../data/study_data.dart';
import '../services/ai_service.dart';
import '../services/print_service.dart';

class ZaojuTab extends StatefulWidget {
  const ZaojuTab({super.key, required this.level});

  final StudyLevel level;

  @override
  State<ZaojuTab> createState() => _ZaojuTabState();
}

class _ZaojuTabState extends State<ZaojuTab> {
  final TextEditingController _wordController = TextEditingController();
  bool _limitCount = false;
  int _targetLen = 30;
  int _count = 3;
  List<String> _sentences = const [];
  bool _loading = false;
  String? _sourceNote;

  static const int _minLen = 20;
  static const int _maxLen = 50;

  @override
  void didUpdateWidget(ZaojuTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.level != oldWidget.level) {
      setState(() {
        _sentences = const [];
        _loading = false;
        _sourceNote = null;
      });
    }
  }

  Future<void> _generate() async {
    final word = _wordController.text.trim();
    if (word.isEmpty) {
      setState(() {
        _sentences = const [];
        _loading = false;
        _sourceNote = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入一个词语')),
      );
      return;
    }

    setState(() {
      _loading = true;
      _sentences = const [];
      _sourceNote = null;
    });

    final ai = await AiService.generateSentences(
      level: widget.level,
      word: word,
      limitCount: _limitCount,
      targetLen: _targetLen,
      count: _count,
    );

    if (!mounted) return;

    if (ai.success && ai.items.isNotEmpty) {
      setState(() {
        _sentences = ai.items;
        _loading = false;
        _sourceNote =
            ai.error == null ? 'AI 在线生成' : 'AI 在线生成（${ai.error}）';
      });
      return;
    }

    setState(() {
      _sentences = _generateOffline(word);
      _loading = false;
      _sourceNote = 'AI 生成失败（${ai.error ?? '未知错误'}），已使用离线生成';
    });
  }

  List<String> _generateOffline(String word) {
    final templates = StudyData.sentenceTemplates[widget.level]!;
    final rng = Random();
    final used = <int>{};
    final result = <String>[];
    for (int i = 0; i < _count && used.length < templates.length; i++) {
      int idx = rng.nextInt(templates.length);
      while (used.contains(idx)) {
        idx = (idx + 1) % templates.length;
      }
      used.add(idx);
      result.add(templates[idx].replaceAll('{w}', word));
    }
    return result;
  }

  Future<void> _print() async {
    if (_sentences.isEmpty) return;
    await PrintService.printZaoJu(
      word: _wordController.text.trim(),
      level: widget.level,
      sentences: _sentences,
      targetLen: _limitCount ? _targetLen : null,
    );
  }

  @override
  void dispose() {
    _wordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          key: const Key('zaoju_word'),
          controller: _wordController,
          maxLength: 4,
          decoration: const InputDecoration(
            labelText: '输入一个词语',
            hintText: '例如：学习',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.edit),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                Icons.format_list_numbered,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              const Text('句子个数'),
              const SizedBox(width: 8),
              Expanded(
                child: Slider(
                  value: _count.toDouble(),
                  min: 1,
                  max: 10,
                  divisions: 9,
                  label: '$_count 句',
                  onChanged: (v) {
                    setState(() {
                      _count = v.round();
                      _sentences = const [];
                      _sourceNote = null;
                    });
                  },
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  '$_count 句',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('限定字数'),
          subtitle: Text('目标字数 $_targetLen 字'),
          value: _limitCount,
          onChanged: (v) {
            setState(() {
              _limitCount = v;
              _sentences = const [];
              _sourceNote = null;
            });
          },
        ),
        if (_limitCount) ...[
          Slider(
            value: _targetLen.toDouble(),
            min: _minLen.toDouble(),
            max: _maxLen.toDouble(),
            divisions: _maxLen - _minLen,
            label: '$_targetLen 字',
            onChanged: (v) {
              setState(() {
                _targetLen = v.round();
              });
            },
            onChangeEnd: (_) {
              setState(() {
                _sentences = const [];
                _sourceNote = null;
              });
            },
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _loading ? null : _generate,
                icon: const Icon(Icons.format_quote),
                label: const Text('生成句子'),
              ),
            ),
            const SizedBox(width: 12),
            IconButton.filled(
              onPressed: _loading ? null : _generate,
              tooltip: '换一组',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 24),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('AI 正在生成句子，请稍候…'),
                ],
              ),
            ),
          )
        else ...[
          if (_sentences.isEmpty)
            Text(
              '输入词语后点击「生成句子」（默认 AI 在线生成）',
              style: TextStyle(color: Colors.grey[600]),
            )
          else ...[
            if (_limitCount)
              Text(
                '目标 $_targetLen 字（实际见每条句子标注）',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            if (_sourceNote != null) ...[
              const SizedBox(height: 4),
              Text(
                _sourceNote!,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.blueGrey[600],
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _loading ? null : () => _print(),
              icon: const Icon(Icons.print),
              label: const Text('打印句子'),
            ),
            const SizedBox(height: 12),
            ..._sentences.asMap().entries.map(
                  (entry) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.value,
                            style: const TextStyle(
                              fontSize: 17,
                              height: 1.5,
                            ),
                          ),
                        const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.bottomRight,
                            child: Text(
                              '字数：${StudyData.charCount(entry.value)}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.blueGrey[600],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ],
      ],
    );
  }
}
