import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/api_config.dart';
import '../config/asr_config.dart';
import '../services/ai_service.dart';

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({super.key});

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  late int _index;

  AsrSettings _asr = const AsrSettings();

  @override
  void initState() {
    super.initState();
    _index = ApiConfig.activeIndex;
    _loadAsr();
  }

  Future<void> _loadAsr() async {
    final asr = await AsrConfig.load();
    if (!mounted) return;
    setState(() => _asr = asr);
  }

  void _syncFromActive() {
    _index = ApiConfig.activeIndex.clamp(0, ApiConfig.profiles.length - 1);
  }

  Future<void> _switchProfile(int index) async {
    await ApiConfig.activateProfile(index);
    if (!mounted) return;
    setState(_syncFromActive);
  }

  Future<void> _openApiConfig() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const _ApiConfigPage()),
    );
    if (!mounted) return;
    setState(_syncFromActive);
  }

  Future<void> _selectEngine(AsrModel model) async {
    setState(() => _asr = _asr.copyWith(activeModel: model));
    await AsrConfig.save(_asr);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('语音识别模型已切换为「${model.label}」')),
    );
  }

  Future<void> _openAsrConfig() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const _AsrConfigPage()),
    );
    if (!mounted) return;
    await _loadAsr();
  }

  Future<void> _exportConfig() async {
    final data = {
      'app': 'study_toolbox',
      'version': 1,
      'api': ApiConfig.exportData(),
      'asr': (await AsrConfig.load()).toJson(),
    };
    if (!mounted) return;
    final json = const JsonEncoder.withIndent('  ').convert(data);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导出配置'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '以下为全部 AI 配置（接口模板 + 语音识别模型）。复制后可通过任意方式发送到其他设备，再在对方设备上「导入配置」即可。',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: SingleChildScrollView(
                  child: SelectableText(
                    json,
                    style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: json));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('配置已复制到剪贴板')),
              );
            },
            icon: const Icon(Icons.copy),
            label: const Text('复制配置'),
          ),
        ],
      ),
    );
  }

  Future<void> _importConfig() async {
    final input = TextEditingController();
    final pasted = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入配置'),
        content: TextField(
          controller: input,
          minLines: 6,
          maxLines: 12,
          decoration: const InputDecoration(
            hintText: '粘贴另一台设备导出的配置 JSON…',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, input.text.trim()),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (pasted == null || pasted.isEmpty || !mounted) return;
    try {
      final data = jsonDecode(pasted) as Map<String, dynamic>;
      await ApiConfig.importData(data['api'] as Map<String, dynamic>);
      await AsrConfig.importData(data['asr'] as Map<String, dynamic>);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('导入失败：配置格式不正确')),
      );
      return;
    }
    if (!mounted) return;
    setState(_syncFromActive);
    await _loadAsr();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('配置已导入并生效')),
    );
  }

  String _apiProfileSummary() {
    final p = ApiConfig.activeProfile;
    final styleName = p.style == ApiStyle.anthropic ? 'Anthropic' : 'OpenAI';
    return '${p.name} · $styleName · ${p.model}';
  }

  String _engineSubtitle(AsrModel model) {
    switch (model) {
      case AsrModel.system:
        return '使用手机系统自带的语音识别';
      case AsrModel.xunfei:
        return _asr.isConfigured
            ? '已配置讯飞凭据'
            : '未配置（点击下方「配置语音模型」填写）';
      case AsrModel.baidu:
        return _asr.isBaiduConfigured
            ? '已配置百度凭据'
            : '未配置（点击下方「配置语音模型」填写）';
    }
  }

  String _asrConfigSummary() {
    final parts = <String>[];
    if (_asr.isConfigured) parts.add('讯飞已配置');
    if (_asr.isBaiduConfigured) parts.add('百度已配置');
    return parts.isEmpty ? '尚未配置讯飞/百度凭据' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ApiConfig.profiles;
    return Scaffold(
      appBar: AppBar(title: const Text('AI 设置')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            key: const Key('ai_settings_page'),
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                '可保存多套接口模板并随时切换，组词造句、AI 对话、背书评分使用当前启用的模板。',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              Text('接口模板', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                key: ValueKey('profile_dropdown_$_index'),
                initialValue: _index,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.swap_horiz),
                ),
                items: [
                  for (var i = 0; i < profiles.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        profiles[i].name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (index) {
                  if (index != null) _switchProfile(index);
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                leading: const Icon(Icons.cloud_outlined),
                title: const Text('配置接口模板'),
                subtitle: Text(
                  _apiProfileSummary(),
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openApiConfig,
              ),
              const SizedBox(height: 32),
              const Divider(),
              const SizedBox(height: 16),
              Text('语音识别（背书助手）', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text(
                '选择「背书助手」使用的语音识别模型。讯飞和百度需在下方「配置语音模型」中填写凭据后可用。',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Card(
                child: RadioGroup<AsrModel>(
                  groupValue: _asr.activeModel,
                  onChanged: (model) {
                    if (model != null) _selectEngine(model);
                  },
                  child: Column(
                    children: [
                      for (final model in AsrModel.values)
                        RadioListTile<AsrModel>(
                          value: model,
                          title: Text(model.label),
                          subtitle: Text(
                            _engineSubtitle(model),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                leading: const Icon(Icons.tune),
                title: const Text('配置语音模型'),
                subtitle: Text(
                  _asrConfigSummary(),
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openAsrConfig,
              ),
              const SizedBox(height: 32),
              const Divider(),
              const SizedBox(height: 16),
              Text('配置导出 / 导入', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text(
                '可将本机全部 AI 设置（接口模板、语音识别模型）导出，在其他设备上导入，方便迁移。',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _exportConfig,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('导出配置'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _importConfig,
                      icon: const Icon(Icons.download),
                      label: const Text('导入配置'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApiConfigPage extends StatefulWidget {
  const _ApiConfigPage();

  @override
  State<_ApiConfigPage> createState() => _ApiConfigPageState();
}

class _ApiConfigPageState extends State<_ApiConfigPage> {
  late final TextEditingController _nameController;
  late final TextEditingController _baseUrlController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _modelController;
  late ApiStyle _style;
  late int _index;
  bool _testing = false;
  String? _testResult;
  bool _testSuccess = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: ApiConfig.activeProfile.name);
    _baseUrlController = TextEditingController(text: ApiConfig.baseUrl);
    _apiKeyController = TextEditingController(text: ApiConfig.apiKey);
    _modelController = TextEditingController(text: ApiConfig.model);
    _syncFromActive();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  void _syncFromActive() {
    _index = ApiConfig.activeIndex.clamp(0, ApiConfig.profiles.length - 1);
    _nameController.text = ApiConfig.activeProfile.name;
    _baseUrlController.text = ApiConfig.baseUrl;
    _apiKeyController.text = ApiConfig.apiKey;
    _modelController.text = ApiConfig.model;
    _style = ApiConfig.style;
    _testResult = null;
  }

  ApiProfile _buildProfile() {
    return ApiProfile(
      name: _nameController.text.trim().isEmpty
          ? ApiConfig.defaultProfileName
          : _nameController.text.trim(),
      baseUrl: _baseUrlController.text,
      apiKey: _apiKeyController.text,
      model: _modelController.text,
      style: _style,
    );
  }

  Future<void> _save() async {
    await ApiConfig.saveProfile(_buildProfile());
    if (!mounted) return;
    setState(_syncFromActive);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('模板「${ApiConfig.activeProfile.name}」已保存')),
    );
  }

  Future<void> _saveAsNew() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        final controller = TextEditingController(text: '我的模板 ${ApiConfig.profiles.length + 1}');
        return AlertDialog(
          title: const Text('另存为新模板'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '模板名称',
              hintText: '例如：智谱 / OpenAI',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    if (name == null || name.isEmpty || !mounted) return;
    await ApiConfig.saveProfile(_buildProfile().copyWith(name: name));
    if (!mounted) return;
    setState(_syncFromActive);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('新模板「$name」已保存')),
    );
  }

  Future<void> _switchProfile(int index) async {
    await ApiConfig.activateProfile(index);
    if (!mounted) return;
    setState(_syncFromActive);
  }

  Future<void> _delete() async {
    if (ApiConfig.profiles.length <= 1) return;
    final name = ApiConfig.activeProfile.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除模板'),
        content: Text('确定删除模板「$name」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ApiConfig.deleteProfile(ApiConfig.activeIndex);
    if (!mounted) return;
    setState(_syncFromActive);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('模板已删除')),
    );
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final result = await AiService.testConnection(profile: _buildProfile());
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = result.error;
      _testSuccess = result.success;
    });
  }

  Future<void> _reset() async {
    await ApiConfig.reset();
    if (!mounted) return;
    setState(_syncFromActive);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已恢复默认设置')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ApiConfig.profiles;
    return Scaffold(
      appBar: AppBar(title: const Text('接口模板配置')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            key: const Key('api_config_page'),
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                '选择要修改的模板，或新建模板。组词造句、AI 对话、背书评分使用当前启用的模板。',
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              Text('选择模板', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      key: ValueKey('profile_dropdown_$_index'),
                      initialValue: _index,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.swap_horiz),
                      ),
                      items: [
                        for (var i = 0; i < profiles.length; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(
                              profiles[i].name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (index) {
                        if (index != null) _switchProfile(index);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: '删除当前模板',
                    onPressed: profiles.length <= 1 ? null : _delete,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: '模板名称',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Text('接口类型', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              SegmentedButton<ApiStyle>(
                segments: const [
                  ButtonSegment(value: ApiStyle.openai, label: Text('OpenAI 兼容')),
                  ButtonSegment(value: ApiStyle.anthropic, label: Text('Anthropic 兼容')),
                ],
                selected: {_style},
                onSelectionChanged: (selection) {
                  setState(() => _style = selection.first);
                },
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _baseUrlController,
                decoration: const InputDecoration(
                  labelText: '接口地址 (Base URL)',
                  hintText: 'https://xxx/v1 或 https://xxx/api/anthropic',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _modelController,
                decoration: const InputDecoration(
                  labelText: '模型名 (Model)',
                  hintText: '如 GLM-4.7-Flash',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _apiKeyController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'API Key',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.save),
                      label: const Text('保存模板'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _testing ? null : _test,
                      icon: const Icon(Icons.wifi_tethering),
                      label: const Text('测试连接'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saveAsNew,
                      icon: const Icon(Icons.add),
                      label: const Text('另存为新模板'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _reset,
                      icon: const Icon(Icons.restore),
                      label: const Text('恢复默认'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (_testing)
                const Center(child: CircularProgressIndicator())
              else if (_testResult != null)
                Card(
                  color: _testSuccess ? Colors.green[50] : Colors.red[50],
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _testResult!,
                      style: TextStyle(
                        color: _testSuccess ? Colors.green[900] : Colors.red[900],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AsrConfigPage extends StatefulWidget {
  const _AsrConfigPage();

  @override
  State<_AsrConfigPage> createState() => _AsrConfigPageState();
}

class _AsrConfigPageState extends State<_AsrConfigPage> {
  final TextEditingController _appId = TextEditingController();
  final TextEditingController _apiKey = TextEditingController();
  final TextEditingController _apiSecret = TextEditingController();
  final TextEditingController _baiduApiKey = TextEditingController();
  final TextEditingController _baiduSecretKey = TextEditingController();
  AsrSettings _current = const AsrSettings();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final asr = await AsrConfig.load();
    if (!mounted) return;
    setState(() {
      _current = asr;
      _appId.text = asr.xunfeiConfig?['appId'] ?? '';
      _apiKey.text = asr.xunfeiConfig?['apiKey'] ?? '';
      _apiSecret.text = asr.xunfeiConfig?['apiSecret'] ?? '';
      _baiduApiKey.text = asr.baiduConfig?['apiKey'] ?? '';
      _baiduSecretKey.text = asr.baiduConfig?['secretKey'] ?? '';
    });
  }

  @override
  void dispose() {
    _appId.dispose();
    _apiKey.dispose();
    _apiSecret.dispose();
    _baiduApiKey.dispose();
    _baiduSecretKey.dispose();
    super.dispose();
  }

  Future<void> _saveXunfei() async {
    final models = Map<String, Map<String, String>>.from(_current.models);
    models[AsrSettings.xunfei] = {
      'appId': _appId.text,
      'apiKey': _apiKey.text,
      'apiSecret': _apiSecret.text,
    };
    await AsrConfig.save(_current.copyWith(models: models));
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('讯飞语音识别设置已保存')),
    );
  }

  Future<void> _saveBaidu() async {
    final models = Map<String, Map<String, String>>.from(_current.models);
    models[AsrSettings.baidu] = {
      'apiKey': _baiduApiKey.text,
      'secretKey': _baiduSecretKey.text,
    };
    await AsrConfig.save(_current.copyWith(models: models));
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('百度语音识别设置已保存')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('语音模型配置')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('讯飞听写', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                '需在讯飞开放平台创建「语音听写（流式版）」应用，将 AppID、APIKey、APISecret 填入下方。',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _appId,
                decoration: const InputDecoration(
                  labelText: '讯飞 AppID',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _apiKey,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '讯飞 APIKey',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _apiSecret,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '讯飞 APISecret',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: _saveXunfei,
                  icon: const Icon(Icons.record_voice_over),
                  label: const Text('保存讯飞设置'),
                ),
              ),
              const SizedBox(height: 24),
              Text('百度语音识别', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text(
                '需在百度智能云创建「短语音识别标准版」应用，将 API Key、Secret Key 填入下方。',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _baiduApiKey,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '百度 API Key',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _baiduSecretKey,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '百度 Secret Key',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: _saveBaidu,
                  icon: const Icon(Icons.mic),
                  label: const Text('保存百度设置'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
