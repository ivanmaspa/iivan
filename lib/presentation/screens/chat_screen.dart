import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:iivan/presentation/providers/chat_provider.dart';
import 'package:iivan/presentation/providers/download_provider.dart';
import 'package:iivan/presentation/widgets/liquid_glass.dart';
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
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'ИИван',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              chatState.isModelLoading
                  ? 'Загрузка модели в память...'
                  : (chatState.selectedModel?.name ?? 'Модель не выбрана'),
              style: const TextStyle(fontSize: 11, color: Color(0xFF7CF7FF)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          if (hubState.downloadedModels.isNotEmpty)
            PopupMenuButton<String>(
              icon: const Icon(Icons.swap_horiz_rounded),
              tooltip: 'Переключить модель',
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
        backgroundColor: const Color(0xFF0A101D).withOpacity(0.92),
        child: SafeArea(
          child: Column(
            children: [
              ListTile(
                title: const Text(
                  'История чатов',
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
            LiquidGlassContainer(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              tintColor: Colors.redAccent,
              borderRadius: 16,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      chatState.error!,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(chatProvider),
                    child: const Text('OK'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: chatState.messages.isEmpty
                ? Center(
                    child: LiquidGlassContainer(
                      margin: const EdgeInsets.all(24),
                      padding: const EdgeInsets.all(20),
                      borderRadius: 24,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            size: 36,
                            color: Color(0xFF7CF7FF),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'ИИван — офлайн ИИ без цензуры',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Скачайте любую модель из живого каталога Hugging Face во вкладке «Модели» или прикрепите PDF / DOCX / код для локального поиска BM25.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: Colors.white70),
                          ),
                        ],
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
                        onRegenerate: isLastAssistant
                            ? notifier.regenerateLastResponse
                            : null,
                      );
                    },
                  ),
          ),
          if (chatState.attachedDocument != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: LiquidGlassPill(
                  selected: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.description, size: 15),
                      const SizedBox(width: 6),
                      Text(
                        '${chatState.attachedDocument!.name} (${chatState.attachedDocument!.chunks.length} чанков)',
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: notifier.clearAttachment,
                        child: const Icon(Icons.close, size: 15),
                      ),
                    ],
                  ),
                ),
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
                          borderRadius: BorderRadius.circular(10),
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
          // Плавающий стеклянный инпут-бар над LiquidGlassNavBar
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 86),
            child: LiquidGlassContainer(
              borderRadius: 28,
              blurSigma: 24,
              variant: LiquidGlassVariant.frosted,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.attach_file_rounded, size: 20),
                    tooltip: 'Документ (.pdf, .docx, .txt, код)',
                    onPressed: notifier.pickAndAttachDocument,
                  ),
                  IconButton(
                    icon: const Icon(Icons.photo_outlined, size: 20),
                    tooltip: 'Галерея',
                    onPressed: () => notifier.pickImage(ImageSource.gallery),
                  ),
                  IconButton(
                    icon: const Icon(Icons.camera_alt_outlined, size: 20),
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
                        hintText: 'Спросить ИИвана...',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (chatState.isGenerating)
                    IconButton.filled(
                      style: IconButton.styleFrom(backgroundColor: Colors.redAccent),
                      icon: const Icon(Icons.stop_rounded),
                      tooltip: 'Стоп',
                      onPressed: notifier.stopGeneration,
                    )
                  else
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF00D2FF).withOpacity(0.85),
                        foregroundColor: Colors.black,
                      ),
                      icon: const Icon(Icons.arrow_upward_rounded),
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
