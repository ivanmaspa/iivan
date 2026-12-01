import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:iivan/presentation/providers/chat_provider.dart';
import 'package:iivan/presentation/providers/download_provider.dart';
import 'package:iivan/presentation/widgets/message_bubble.dart';
import 'package:iivan/presentation/widgets/ram_warning_dialog.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
    );
  }

  Future<void> _send() async {
    final text = _inputController.text;
    if (text.trim().isEmpty && ref.read(chatProvider).pendingImages.isEmpty) {
      return;
    }
    _inputController.clear();
    await ref.read(chatProvider.notifier).sendMessage(text);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);
    final hubState = ref.watch(modelsHubProvider);
    final notifier = ref.read(chatProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('ИИван (Beta)', style: TextStyle(fontSize: 16)),
            Text(
              chatState.isModelLoading
                  ? 'Загрузка модели в память...'
                  : (chatState.selectedModel?.name ?? 'Модель не выбрана'),
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
        actions: [
          if (hubState.downloadedModels.isNotEmpty)
            PopupMenuButton<String>(
              icon: const Icon(Icons.swap_horiz),
              tooltip: 'Быстро переключить модель',
              onSelected: (modelId) async {
                final model = hubState.downloadedModels
                    .firstWhere((m) => m.id == modelId);
                final check = await notifier.checkModelMemory(model);
                if (!context.mounted) return;
                final ok = await showRamWarningDialog(context, check);
                if (ok) {
                  await notifier.loadModel(model);
                }
              },
              itemBuilder: (_) => hubState.downloadedModels
                  .map(
                    (m) => PopupMenuItem(
                      value: m.id,
                      child: Text(m.name),
                    ),
                  )
                  .toList(),
            ),
          IconButton(
            icon: const Icon(Icons.add_comment_outlined),
            tooltip: 'Новый чат',
            onPressed: notifier.createNewChat,
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              ListTile(
                title: const Text(
                  'История чатов (SQLite)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    notifier.createNewChat();
                    Navigator.pop(context);
                  },
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  itemCount: chatState.sessions.length,
                  itemBuilder: (_, idx) {
                    final s = chatState.sessions[idx];
                    final selected = s.id == chatState.activeSession?.id;
                    return ListTile(
                      selected: selected,
                      title: Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => notifier.deleteSession(s.id),
                      ),
                      onTap: () {
                        notifier.selectSession(s);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          if (chatState.error != null)
            MaterialBanner(
              content: Text(chatState.error!),
              backgroundColor: Colors.red.withOpacity(0.15),
              actions: [
                TextButton(
                  onPressed: () => ref.invalidate(chatProvider),
                  child: const Text('Скрыть'),
                ),
              ],
            ),
          Expanded(
            child: chatState.messages.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Полностью локальный ИИ без облака и цензуры.\n'
                        'Загрузите модель во вкладке «Модели» или прикрепите PDF / DOCX / код для локального RAG.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: chatState.messages.length,
                    itemBuilder: (_, index) {
                      final msg = chatState.messages[index];
                      final isLastAssistant =
                          index == chatState.messages.length - 1 &&
                              msg.role == 'assistant' &&
                              !chatState.isGenerating;
                      return MessageBubble(
                        message: msg,
                        isLastAssistant: isLastAssistant,
                        onRegenerate:
                            isLastAssistant ? notifier.regenerateLastResponse : null,
                      );
                    },
                  ),
          ),
          if (chatState.attachedDocument != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              alignment: Alignment.centerLeft,
              child: InputChip(
                avatar: const Icon(Icons.description, size: 16),
                label: Text(
                  '${chatState.attachedDocument!.name} '
                  '(${chatState.attachedDocument!.chunks.length} чанков)',
                  style: const TextStyle(fontSize: 12),
                ),
                onDeleted: notifier.clearAttachment,
              ),
            ),
          if (chatState.pendingImages.isNotEmpty)
            SizedBox(
              height: 68,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: chatState.pendingImages.map((path) {
                  return Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8, top: 4),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File(path),
                            width: 58,
                            height: 58,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 2,
                        top: 0,
                        child: InkWell(
                          onTap: () => notifier.removePendingImage(path),
                          child: const CircleAvatar(
                            radius: 10,
                            child: Icon(Icons.close, size: 12),
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.attach_file),
                    tooltip: 'Документ (.pdf, .docx, .txt, код)',
                    onPressed: notifier.pickAndAttachDocument,
                  ),
                  IconButton(
                    icon: const Icon(Icons.photo_outlined),
                    tooltip: 'Фото (галерея)',
                    onPressed: () => notifier.pickImage(ImageSource.gallery),
                  ),
                  IconButton(
                    icon: const Icon(Icons.camera_alt_outlined),
                    tooltip: 'Камера',
                    onPressed: () => notifier.pickImage(ImageSource.camera),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Запрос...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (chatState.isGenerating)
                    IconButton.filled(
                      style: IconButton.styleFrom(backgroundColor: Colors.red),
                      icon: const Icon(Icons.stop),
                      tooltip: 'Стоп',
                      onPressed: notifier.stopGeneration,
                    )
                  else
                    IconButton.filled(
                      icon: const Icon(Icons.send),
                      onPressed: _send,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
