import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/beishu_data.dart';
import '../services/ai_service.dart';
import '../services/beishu_service.dart';
import '../services/beishu_speech.dart';

enum _Phase { editing, ready, reciting, result }

class BeishuAssistantPage extends StatefulWidget {
  const BeishuAssistantPage({super.key});

  @override
  State<BeishuAssistantPage> createState() => _BeishuAssistantPageState();
}

class _BeishuAssistantPageState extends State<BeishuAssistantPage> {
  _Phase _phase = _Phase.editing;

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();

  String? _currentTextId;
  String? _recited;
  String? _reciteError;
  bool _scoring = false;

  double? _matchPercent;
  String? _grade;
  String? _aiComment;
  bool _aiLoading = false;

  final ScrollController _historyScrollController = ScrollController();

  @override
  void dispose() {
    _historyScrollController.dispose();
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  String get _content => _contentController.text.trim();
  String get _title =>
      _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : '未命名课文';

  void _resetResult() {
    _recited = null;
    _reciteError = null;
    _scoring = false;
    _matchPercent = null;
    _grade = null;
    _aiComment = null;
    _aiLoading = false;
  }

  void _backToReady() {
    setState(() {
      _resetResult();
      _phase = _Phase.ready;
    });
  }

  void _backToEditing() {
    setState(() {
      _resetResult();
      _currentTextId = null;
      _phase = _Phase.editing;
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('剪贴板中没有可用的文本')),
      );
      return;
    }
    setState(() => _contentController.text = text);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已从剪贴板粘贴 ${text.length} 个字符')),
    );
  }

  Future<void> _importFromFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt'],
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    String text;
    try {
      if (file.bytes != null) {
        text = utf8.decode(file.bytes!);
      } else if (file.path != null) {
        text = await File(file.path!).readAsString();
      } else {
        throw const FormatException('无法读取文件内容');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('读取文件失败：$e')),
      );
      return;
    }
    if (!mounted) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('文件内容为空')),
      );
      return;
    }
    setState(() {
      if (_titleController.text.trim().isEmpty) {
        _titleController.text = file.name.replaceAll(RegExp(r'\.txt$'), '');
      }
      _contentController.text = trimmed;
    });
  }

  Future<void> _saveToLibrary() async {
    if (_content.isEmpty) return;
    final text = RecitationText(
      id: _currentTextId ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: _title,
      content: _content,
      createdAt: DateTime.now(),
    );
    await BeishuStorage.saveText(text);
    if (!mounted) return;
    setState(() => _currentTextId = text.id);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已保存到文本库')),
    );
  }

  Future<void> _startReciting() async {
    if (_content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先输入或选择要背诵的文本')),
      );
      return;
    }
    setState(() {
      _resetResult();
      _phase = _Phase.reciting;
    });
    await _listenOnce();
  }

  Future<void> _listenOnce() async {
    final result = await BeishuSpeech.recognize(
      prompt: '请开始背诵课文，背完后点击完成',
      context: context,
    );
    if (!mounted) return;
    if (result.success) {
      setState(() {
        _recited = result.text;
        _reciteError = null;
      });
    } else {
      setState(() {
        _recited = null;
        _reciteError = result.error;
      });
    }
  }

  Future<void> _endReciting() async {
    final spoken = _recited;
    if (spoken == null || spoken.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('还没有识别到背诵内容，请重新开始语音识别')),
      );
      return;
    }
    setState(() {
      _scoring = true;
      _matchPercent = null;
      _grade = null;
      _aiComment = null;
      _aiLoading = false;
    });
    final config = await BeishuStorage.loadGradeConfig();
    final percent = await BeishuService.matchPercentAsync(_content, spoken);
    final grade = BeishuService.gradeFor(percent, config);

    if (!mounted) return;
    final record = RecitationRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      textId: _currentTextId ?? '',
      textTitle: _title,
      original: _content,
      spoken: spoken,
      matchPercent: percent,
      grade: grade,
      aiComment: '',
      createdAt: DateTime.now(),
    );
    await BeishuStorage.saveRecord(record);
    if (!mounted) return;
    setState(() {
      _scoring = false;
      _matchPercent = percent;
      _grade = grade;
      _phase = _Phase.result;
    });
    _loadAiComment(record);
  }

  Future<void> _loadAiComment(RecitationRecord record) async {
    if (!mounted) return;
    setState(() => _aiLoading = true);
    final ai = await AiService.scoreRecitation(
      original: record.original,
      spoken: record.spoken,
      matchPercent: record.matchPercent,
      grade: record.grade,
    );
    if (!mounted) return;
    if (ai.comment?.isNotEmpty == true) {
      final updated = RecitationRecord(
        id: record.id,
        textId: record.textId,
        textTitle: record.textTitle,
        original: record.original,
        spoken: record.spoken,
        matchPercent: record.matchPercent,
        grade: record.grade,
        aiComment: ai.comment!,
        createdAt: record.createdAt,
      );
      await BeishuStorage.updateRecord(updated);
      if (!mounted) return;
      setState(() {
        _aiComment = ai.comment;
        _aiLoading = false;
      });
    } else {
      setState(() => _aiLoading = false);
    }
  }

  Future<void> _openLibrary() async {
    List<RecitationText> texts;
    try {
      texts = await BeishuStorage.loadTexts();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('读取文本库失败：$e')),
      );
      return;
    }
    if (!mounted) return;
    await showDialog<RecitationText>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('从文本库选择'),
        content: SizedBox(
          width: double.maxFinite,
          child: texts.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('文本库为空。先在编辑页输入课文，点击「保存到文本库」后即可在此选择。'),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final t in texts)
                        ListTile(
                          title: Text(t.title),
                          subtitle: Text(
                            '${t.content.length} 字',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: IconButton(
                            tooltip: '删除',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  title: const Text('删除课文'),
                                  content: Text('确定从文本库删除「${t.title}」吗？'),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(dialogContext, false),
                                      child: const Text('取消'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(dialogContext, true),
                                      child: const Text('删除'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed != true || !mounted) return;
                              await BeishuStorage.deleteText(t.id);
                              if (context.mounted) Navigator.pop(context);
                              if (mounted) _openLibrary();
                            },
                          ),
                          onTap: () => Navigator.pop(context, t),
                        ),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
        ],
      ),
    ).then((selected) {
      if (selected != null) _loadText(selected);
    });
  }

  void _loadText(RecitationText text) {
    setState(() {
      _titleController.text = text.title;
      _contentController.text = text.content;
      _currentTextId = text.id;
      _resetResult();
      _phase = _Phase.ready;
    });
  }

  Future<void> _openHistory() async {
    List<RecitationRecord> records;
    try {
      records = await BeishuStorage.loadRecords();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('读取背书记录失败：$e')),
      );
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('背书历史'),
        content: SizedBox(
          width: double.maxFinite,
          child: records.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('还没有背书记录。完成一次背诵后会自动保存（最多保留 10 条）。'),
                )
              : _buildHistoryList(records),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryList(List<RecitationRecord> records) {
    final needsScroll = records.length > 4;
    final list = ListView.builder(
      controller: needsScroll ? _historyScrollController : null,
      shrinkWrap: !needsScroll,
      itemCount: records.length,
      itemExtent: _HistoryTile.tileHeight,
      itemBuilder: (context, i) {
        final record = records[i];
        return _HistoryTile(
          record: record,
          onTap: () => _showRecordDetail(context, record),
        );
      },
    );
    if (!needsScroll) return list;
    return SizedBox(
      height: 4 * _HistoryTile.tileHeight,
      child: Scrollbar(
        controller: _historyScrollController,
        thumbVisibility: true,
        child: list,
      ),
    );
  }

  void _showRecordDetail(BuildContext context, RecitationRecord record) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(record.textTitle),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    '${record.matchPercent.round()}分',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  _GradeBadge(grade: record.grade),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _formatTime(record.createdAt),
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const Divider(height: 24),
              const Text('原文', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(record.original),
              const Divider(height: 24),
              const Text('我的背诵', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(record.spoken.isEmpty ? '（未识别到内容）' : record.spoken),
              if (record.aiComment.isNotEmpty) ...[
                const Divider(height: 24),
                const Text('AI 点评', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(record.aiComment),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _openGradeSettings() async {
    final config = await BeishuStorage.loadGradeConfig();
    if (!mounted) return;
    final excellent = TextEditingController(text: _num(config.excellent));
    final good = TextEditingController(text: _num(config.good));
    final medium = TextEditingController(text: _num(config.medium));
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('匹配度等级设置'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '按匹配百分比给背书打分，可自定义各等级分数线（需依次递减）。',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 16),
            _PercentField(
              controller: excellent,
              label: '优秀 ≥（%）',
              hint: '默认 95',
            ),
            const SizedBox(height: 12),
            _PercentField(
              controller: good,
              label: '良好 ≥（%）',
              hint: '默认 90',
            ),
            const SizedBox(height: 12),
            _PercentField(
              controller: medium,
              label: '中等 ≥（%）',
              hint: '默认 80，低于此值为不合格',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              final newConfig = GradeConfig(
                excellent: double.tryParse(excellent.text.trim()) ?? 95,
                good: double.tryParse(good.text.trim()) ?? 90,
                medium: double.tryParse(medium.text.trim()) ?? 80,
              );
              if (!newConfig.validate()) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('分数线需满足：优秀 > 良好 > 中等，且都在 0-100 之间')),
                );
                return;
              }
              await BeishuStorage.saveGradeConfig(newConfig);
              if (context.mounted) Navigator.pop(context);
              if (!mounted) return;
              ScaffoldMessenger.of(this.context).showSnackBar(
                const SnackBar(content: Text('等级设置已保存')),
              );
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  String _num(double v) {
    return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('背书助手'),
        actions: [
          IconButton(
            tooltip: '文本库',
            icon: const Icon(Icons.folder_outlined),
            onPressed: _openLibrary,
          ),
          IconButton(
            tooltip: '背书历史',
            icon: const Icon(Icons.history),
            onPressed: _openHistory,
          ),
          IconButton(
            tooltip: '等级设置',
            icon: const Icon(Icons.tune),
            onPressed: _openGradeSettings,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: switch (_phase) {
            _Phase.editing => _buildEditing(),
            _Phase.ready => _buildReady(),
            _Phase.reciting => _buildReciting(),
            _Phase.result => _buildResult(),
          },
        ),
      ),
    );
  }

  // ---------- 编辑态 ----------

  Widget _buildEditing() {
    return ListView(
      key: const Key('beishu_editing'),
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          '粘贴、导入或手写输入要背诵的课文，也可以从文本库中选择。'
          '直接点击「开始背书」即可，以当前输入的字符为准。',
          style: TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _titleController,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: '课文标题（可选）',
            hintText: '例如：《静夜思》',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _contentController,
          minLines: 8,
          maxLines: 16,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: '课文内容',
            hintText: '在此粘贴课文，或点击下方按钮导入…',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pasteFromClipboard,
                icon: const Icon(Icons.content_paste),
                label: const Text('粘贴剪贴板'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _importFromFile,
                icon: const Icon(Icons.file_open),
                label: const Text('导入文本文件'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _openLibrary,
                icon: const Icon(Icons.folder_open),
                label: const Text('从文本库选择'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _content.isEmpty ? null : _saveToLibrary,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('保存到文本库'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _content.isEmpty ? null : _startReciting,
          icon: const Icon(Icons.mic),
          label: const Text('开始背书'),
        ),
        if (_content.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '共 ${_content.length} 字，点击「开始背书」后文本将隐藏，系统语音识别将打开。',
            style: const TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ],
      ],
    );
  }

  // ---------- 就绪态 ----------

  Widget _buildReady() {
    return ListView(
      key: const Key('beishu_ready'),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            Text(
              '${_content.length} 字',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          '熟读后点击「开始背书」，文本会暂时隐藏，请开口背诵。',
          style: TextStyle(color: Colors.grey, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              _content,
              style: const TextStyle(fontSize: 16, height: 1.8),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _startReciting,
          icon: const Icon(Icons.mic),
          label: const Text('开始背书'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _backToEditing,
                icon: const Icon(Icons.edit),
                label: const Text('修改文本'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _saveToLibrary,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('保存到文本库'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------- 背书中 ----------

  Widget _buildReciting() {
    return Column(
      key: const Key('beishu_reciting'),
      children: [
        Material(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_off,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('文本已隐藏，正在背诵。请开口背诵，结束后点击「结束背书」。'),
                ),
              ],
            ),
          ),
        ),
        if (_reciteError != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  '$_reciteError\n\n可点击「重新开始语音」再试一次，或点击「退出背诵」查看原文。',
                  style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                ),
              ),
            ),
          )
        else if (_recited != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '已识别到 ${_recited!.length} 个字，点击「结束背书」查看评分',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(_recited!, style: const TextStyle(height: 1.6)),
                  ],
                ),
              ),
            ),
          )
        else
          const Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.mic, size: 48, color: Colors.grey),
                  SizedBox(height: 12),
                  Text('语音识别已打开，请开始背诵…', style: TextStyle(color: Colors.grey)),
                ],
              ),
            ),
          ),
        if (_reciteError == null && _recited != null)
          const Spacer(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _scoring ? null : _endReciting,
                  icon: _scoring
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(_scoring ? 'AI 正在点评…' : '结束背书'),
                ),
              ),
              if (_recited == null && _reciteError == null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _backToReady,
                  icon: const Icon(Icons.visibility),
                  label: const Text('退出背诵，查看原文'),
                ),
              ],
              if (_reciteError != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _scoring ? null : _listenOnce,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重新开始语音'),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _backToReady,
                  icon: const Icon(Icons.visibility),
                  label: const Text('退出背诵，查看原文'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ---------- 结果态 ----------

  Widget _buildResult() {
    final config = _matchPercent ?? 0;
    return ListView(
      key: const Key('beishu_result'),
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  '背诵评分',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${config.round()}分',
                  style: Theme.of(
                    context,
                  ).textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 12),
                _GradeBadge(grade: _grade ?? ''),
                const SizedBox(height: 12),
                const Text(
                  '得分 = 背诵内容与原文一致的字数比例（满分 100 分）',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_aiLoading)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text('AI 正在检查背错、背漏的地方…'),
                  ),
                ],
              ),
            ),
          )
        else if (_aiComment != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AI 检查结果',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(_aiComment!, style: const TextStyle(height: 1.6)),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('原文', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SelectableText(_content, style: const TextStyle(height: 1.7)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('我的背诵（语音识别结果）', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SelectableText(
                  _recited?.isNotEmpty == true ? _recited! : '（未识别到内容）',
                  style: const TextStyle(height: 1.7),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _backToEditing,
                icon: const Icon(Icons.replay),
                label: const Text('重新背诵'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _openHistory,
                icon: const Icon(Icons.history),
                label: const Text('查看历史'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _GradeBadge extends StatelessWidget {
  const _GradeBadge({required this.grade});
  final String grade;

  Color get _color {
    switch (grade) {
      case '优秀':
        return Colors.green;
      case '良好':
        return Colors.teal;
      case '中等':
        return Colors.orange;
      case '不合格':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _color),
      ),
      child: Text(
        grade,
        style: TextStyle(
          color: _color,
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.record,
    required this.onTap,
  });

  static const double tileHeight = 64;

  final RecitationRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.textTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${record.matchPercent.round()}分  ·  ${_formatTime(record.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _gradeColor(record.grade).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                record.grade,
                style: TextStyle(
                  fontSize: 12,
                  color: _gradeColor(record.grade),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _gradeColor(String grade) {
  switch (grade) {
    case '优秀':
      return Colors.green;
    case '良好':
      return Colors.teal;
    case '中等':
      return Colors.orange;
    case '不合格':
      return Colors.red;
    default:
      return Colors.grey;
  }
}

String _formatTime(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}

class _PercentField extends StatelessWidget {
  const _PercentField({required this.controller, required this.label, this.hint});

  final TextEditingController controller;
  final String label;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        suffixIcon: const Padding(
          padding: EdgeInsets.all(12),
          child: Text('%', style: TextStyle(color: Colors.grey)),
        ),
      ),
    );
  }
}
