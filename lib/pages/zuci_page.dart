import 'package:flutter/material.dart';

import '../data/study_data.dart';
import '../services/ai_service.dart';
import '../services/print_service.dart';

class ZuciTab extends StatefulWidget {
  const ZuciTab({super.key, required this.level});

  final StudyLevel level;

  @override
  State<ZuciTab> createState() => _ZuciTabState();
}

class _ZuciTabState extends State<ZuciTab> {
  final TextEditingController _charController = TextEditingController();
  String? _resultChar;
  List<String> _words = const [];
  String _message = '请选择一个汉字后点击「组词」';
  bool _loading = false;
  String? _sourceNote;

  static final RegExp _han = RegExp(r'[\u4e00-\u9fff]');

  @override
  void didUpdateWidget(ZuciTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.level != oldWidget.level) {
      setState(() {
        _resultChar = null;
        _words = const [];
        _message = '请选择一个汉字后点击「组词」';
        _loading = false;
        _sourceNote = null;
      });
    }
  }

  Future<void> _makeWords() async {
    final input = _charController.text.trim();
    if (input.isEmpty || !_han.hasMatch(input)) {
      setState(() {
        _message = '请输入一个汉字';
        _resultChar = null;
        _words = const [];
        _sourceNote = null;
        _loading = false;
      });
      return;
    }
    final char = input.characters.first;

    setState(() {
      _loading = true;
      _resultChar = char;
      _words = const [];
      _sourceNote = null;
      _message = '';
    });

    final ai = await AiService.generateZuCi(level: widget.level, char: char);

    if (!mounted) return;

    if (ai.success && ai.items.isNotEmpty) {
      setState(() {
        _words = ai.items;
        _loading = false;
        _sourceNote = 'AI 在线生成';
      });
      return;
    }

    final local = StudyData.wordDict[widget.level]?[char] ?? const [];
    if (local.isNotEmpty) {
      setState(() {
        _words = local;
        _loading = false;
        _sourceNote = 'AI 生成失败（${ai.error ?? '未知错误'}），已使用本地词库';
      });
      return;
    }

    setState(() {
      _words = const [];
      _loading = false;
      _message = '「$char」本地词库未收录，AI 生成也失败了：${ai.error ?? '未知错误'}';
    });
  }

  Future<void> _print() async {
    if (_words.isEmpty) return;
    await PrintService.printZuCi(
      char: _resultChar!,
      level: widget.level,
      words: _words,
    );
  }

  @override
  void dispose() {
    _charController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          key: const Key('zuci_char'),
          controller: _charController,
          maxLength: 1,
          decoration: const InputDecoration(
            labelText: '输入一个汉字',
            hintText: '例如：学',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.input),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _loading ? null : _makeWords,
          icon: const Icon(Icons.library_books),
          label: const Text('组词'),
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
                  Text('AI 正在组词，请稍候…'),
                ],
              ),
            ),
          )
        else if (_resultChar != null && _words.isNotEmpty) ...[
          Text(
            '「$_resultChar」可以组成（${widget.level.label}）：',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            _sourceNote ?? '',
            style: TextStyle(fontSize: 13, color: Colors.blueGrey[600]),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _loading ? null : () => _print(),
                  icon: const Icon(Icons.print),
                  label: const Text('打印'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _loading ? null : _makeWords,
                  icon: const Icon(Icons.refresh),
                  label: const Text('换一组'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ..._words.map(
            (word) => Card(
              child: ListTile(
                title: Text(
                  word,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    StudyData.pinyinOf(word),
                    style: TextStyle(
                      fontSize: 15,
                      color: Colors.blueGrey[600],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ] else
          Text(
            _message,
            style: const TextStyle(fontSize: 15, color: Colors.grey),
          ),
      ],
    );
  }
}
