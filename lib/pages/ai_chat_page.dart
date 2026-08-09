import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/chat_service.dart';

class AiChatPage extends StatefulWidget {
  const AiChatPage({super.key});

  @override
  State<AiChatPage> createState() => _AiChatPageState();
}

class _AiChatPageState extends State<AiChatPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<ChatMessage> _messages = [];
  final List<ChatAttachment> _pendingAttachments = [];
  bool _sending = false;
  bool _searchEnabled = true;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickAttachments() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.any,
    );
    if (result == null || !mounted) return;
    final picked = <ChatAttachment>[];
    for (final f in result.files) {
      final path = f.path;
      if (path == null) continue;
      final att = await ChatAttachment.fromFile(path: path, name: f.name);
      picked.add(att);
    }
    if (picked.isEmpty || !mounted) return;
    setState(() => _pendingAttachments.addAll(picked));
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if ((text.isEmpty && _pendingAttachments.isEmpty) || _sending) return;

    final attachments = List<ChatAttachment>.from(_pendingAttachments);
    setState(() {
      _sending = true;
      _pendingAttachments.clear();
      _input.clear();
      _messages.add(ChatMessage(
        role: ChatRole.user,
        text: text,
        attachments: attachments,
      ));
      _messages.add(const ChatMessage(role: ChatRole.assistant, text: ''));
    });
    _scrollToBottom();

    final history = List<ChatMessage>.from(_messages)..removeLast();
    try {
      await ChatService.send(
        history,
        searchEnabled: _searchEnabled,
        onDelta: (delta) {
          if (!mounted) return;
          setState(() {
            final lastIdx = _messages.length - 1;
            final current = _messages[lastIdx];
            _messages[lastIdx] = current.copyWith(text: current.text + delta);
          });
          _scrollToBottom();
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final lastIdx = _messages.length - 1;
        final current = _messages[lastIdx];
        _messages[lastIdx] = current.copyWith(
          text: current.text.isEmpty ? '出错了：$e' : '${current.text}\n\n出错了：$e',
          isError: true,
        );
      });
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI 对话')),
      body: Column(
        children: [
          Expanded(child: _buildMessageList()),
          if (_pendingAttachments.isNotEmpty) _buildPendingBar(),
          const Divider(height: 1),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildMessageList() {
    if (_messages.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            '和 AI 对话，也可以上传图片、视频或文件让 AI 帮你分析',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 15),
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(12),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        return _MessageBubble(message: _messages[index]);
      },
    );
  }

  Widget _buildPendingBar() {
    return Container(
      color: Colors.grey.shade100,
      child: SizedBox(
        height: 72,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(8),
          children: [
            for (var i = 0; i < _pendingAttachments.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _AttachmentChip(
                  attachment: _pendingAttachments[i],
                  onRemove: () {
                    setState(() => _pendingAttachments.removeAt(i));
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Row(
          children: [
            IconButton(
              tooltip: _searchEnabled ? '联网搜索已开启，点击关闭' : '联网搜索已关闭，点击开启',
              onPressed: _sending ? null : () {
                setState(() => _searchEnabled = !_searchEnabled);
              },
              icon: Icon(
                Icons.public,
                color: _searchEnabled
                    ? Theme.of(context).colorScheme.primary
                    : Colors.grey,
              ),
            ),
            IconButton(
              tooltip: '上传图片 / 视频 / 文件',
              onPressed: _sending ? null : _pickAttachments,
              icon: const Icon(Icons.attach_file),
            ),
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  hintText: '请输入问题…',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(24)),
                  ),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              tooltip: '发送',
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == ChatRole.user;
    final colorScheme = Theme.of(context).colorScheme;
    final bg = isUser ? colorScheme.primary : colorScheme.surfaceContainerHighest;
    final fg = isUser ? colorScheme.onPrimary : colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: math.min(MediaQuery.of(context).size.width * 0.82, 640),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isUser ? 16 : 4),
              bottomRight: Radius.circular(isUser ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.attachments.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final att in message.attachments)
                      _AttachmentThumb(attachment: att),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              SelectableText(
                message.text,
                style: TextStyle(
                  color: fg,
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
              if (message.isError)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '发送失败',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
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

class _AttachmentThumb extends StatelessWidget {
  const _AttachmentThumb({required this.attachment});
  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context) {
    final isImage = attachment.mediaType == MediaType.image;
    return Tooltip(
      message: attachment.name,
      child: isImage
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(
                File(attachment.path),
                width: 96,
                height: 96,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const _FileIconPlaceholder(size: 96),
              ),
            )
          : const _FileIconPlaceholder(size: 80),
    );
  }
}

class _FileIconPlaceholder extends StatelessWidget {
  const _FileIconPlaceholder({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      color: Colors.grey.shade300,
      child: const Icon(Icons.insert_drive_file, color: Colors.white, size: 32),
    );
  }
}

class _AttachmentChip extends StatelessWidget {
  const _AttachmentChip({required this.attachment, required this.onRemove});
  final ChatAttachment attachment;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isImage = attachment.mediaType == MediaType.image;
    return Container(
      width: 56,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (isImage)
            Image.file(
              File(attachment.path),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(Icons.insert_drive_file),
            )
          else
            const Center(child: Icon(Icons.insert_drive_file)),
          Positioned(
            top: 2,
            right: 2,
            child: InkWell(
              onTap: onRemove,
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}