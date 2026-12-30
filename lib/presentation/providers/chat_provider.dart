import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iivan/core/utils/gguf_metadata.dart';
import 'package:iivan/core/utils/memory_guard.dart';
import 'package:iivan/data/database/chat_database.dart';
import 'package:iivan/data/models/chat_message.dart';
import 'package:iivan/data/models/document_chunk.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:iivan/presentation/providers/settings_provider.dart';
import 'package:iivan/services/document_parser/bm25_retriever.dart';
import 'package:iivan/services/document_parser/document_parser_service.dart';
import 'package:iivan/services/document_parser/text_chunker.dart';
import 'package:iivan/services/llm/chat_template_formatter.dart';
import 'package:iivan/services/llm/llama_isolate_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

class AttachedDocument {
  final String name;
  final List<DocumentChunk> chunks;

  const AttachedDocument({required this.name, required this.chunks});
}

class ChatState {
  final List<ChatSession> sessions;
  final ChatSession? activeSession;
  final List<ChatMessage> messages;
  final LocalModel? selectedModel;
  final bool isModelLoading;
  final bool isGenerating;
  final AttachedDocument? attachedDocument;
  final List<String> pendingImages;
  final String? error;

  const ChatState({
    this.sessions = const [],
    this.activeSession,
    this.messages = const [],
    this.selectedModel,
    this.isModelLoading = false,
    this.isGenerating = false,
    this.attachedDocument,
    this.pendingImages = const [],
    this.error,
  });

  ChatState copyWith({
    List<ChatSession>? sessions,
    ChatSession? activeSession,
    List<ChatMessage>? messages,
    LocalModel? selectedModel,
    bool? isModelLoading,
    bool? isGenerating,
    AttachedDocument? attachedDocument,
    bool clearAttachment = false,
    List<String>? pendingImages,
    String? error,
  }) {
    return ChatState(
      sessions: sessions ?? this.sessions,
      activeSession: activeSession ?? this.activeSession,
      messages: messages ?? this.messages,
      selectedModel: selectedModel ?? this.selectedModel,
      isModelLoading: isModelLoading ?? this.isModelLoading,
      isGenerating: isGenerating ?? this.isGenerating,
      attachedDocument:
          clearAttachment ? null : (attachedDocument ?? this.attachedDocument),
      pendingImages: pendingImages ?? this.pendingImages,
      error: error,
    );
  }
}

class ChatNotifier extends StateNotifier<ChatState> {
  final Ref _ref;
  final ChatDatabase _db = ChatDatabase.instance;
  final LlamaIsolateService _llama = LlamaIsolateService();
  final MemoryGuard _memoryGuard = MemoryGuard();
  final DocumentParserService _parser = DocumentParserService();
  final TextChunker _chunker = const TextChunker();
  final Bm25Retriever _bm25 = const Bm25Retriever();
  final ImagePicker _imagePicker = ImagePicker();

  StreamSubscription<GenerationTokenEvent>? _genSub;

  ChatNotifier(this._ref) : super(const ChatState()) {
    _init();
  }

  Future<void> _init() async {
    final sessions = await _db.getChats();
    if (sessions.isNotEmpty) {
      await selectSession(sessions.first);
    } else {
      await createNewChat();
    }
  }

  Future<void> createNewChat() async {
    final now = DateTime.now();
    final session = ChatSession(
      id: 'chat_${now.millisecondsSinceEpoch}',
      title: 'Новый чат',
      modelId: state.selectedModel?.id,
      createdAt: now,
      updatedAt: now,
    );
    await _db.upsertChat(session);
    final sessions = await _db.getChats();
    state = state.copyWith(
      sessions: sessions,
      activeSession: session,
      messages: const [],
      clearAttachment: true,
      pendingImages: const [],
    );
  }

  Future<void> selectSession(ChatSession session) async {
    final messages = await _db.getMessages(session.id);
    final sessions = await _db.getChats();
    state = state.copyWith(
      sessions: sessions,
      activeSession: session,
      messages: messages,
      clearAttachment: true,
      pendingImages: const [],
    );
  }

  Future<void> deleteSession(String chatId) async {
    await _db.deleteChat(chatId);
    final sessions = await _db.getChats();
    if (sessions.isEmpty) {
      await createNewChat();
    } else {
      await selectSession(sessions.first);
    }
  }

  /// Проверяет память перед загрузкой модели (55% iOS / 65% Android).
  Future<MemoryCheckResult> checkModelMemory(LocalModel model) async {
    final params = _ref.read(settingsProvider);
    return _memoryGuard.checkBeforeModelLoad(
      modelPath: model.localPath ?? '',
      mmprojPath: model.mmprojLocalPath,
      nCtx: params.nCtx,
    );
  }

  Future<bool> loadModel(LocalModel model) async {
    if (model.localPath == null) return false;
    state = state.copyWith(isModelLoading: true, error: null);

    // Проверяем заголовок GGUF до запуска llama.cpp: адаптеры, mmproj,
    // сплиты и неизвестные архитектуры дают понятную причину вместо
    // «Could not load model».
    final header = await GgufMetadataReader().inspectFile(
      model.localPath!,
      fileName: model.fileName,
    );
    if (!header.isLoadableModel) {
      state = state.copyWith(
        isModelLoading: false,
        error: 'Неподходящий файл модели: ${header.validationError}',
      );
      return false;
    }

    try {
      final params = _ref.read(settingsProvider);
      await _llama.loadModel(
        modelPath: model.localPath!,
        mmprojPath: model.mmprojLocalPath,
        params: params,
      );
      state = state.copyWith(selectedModel: model, isModelLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(
        isModelLoading: false,
        error: 'Ошибка загрузки модели: $e',
      );
      return false;
    }
  }

  /// Офлайн-парсинг документа (.pdf, .docx, .txt, код) и чанкинг.
  Future<void> pickAndAttachDocument() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any);
    if (res == null || res.files.isEmpty) return;
    final path = res.files.first.path;
    if (path == null) return;

    if (!_parser.isSupported(path)) {
      state = state.copyWith(
        error: 'Формат файла не поддерживается. Доступны: .pdf, .docx, .txt, код.',
      );
      return;
    }

    try {
      final text = await _parser.extractTextFromFile(path);
      final name = p.basename(path);
      final chunks = _chunker.chunk(documentName: name, text: text);
      state = state.copyWith(
        attachedDocument: AttachedDocument(name: name, chunks: chunks),
        error: null,
      );
    } catch (e) {
      state = state.copyWith(error: 'Ошибка чтения документа: $e');
    }
  }

  Future<void> pickImage(ImageSource source) async {
    final file = await _imagePicker.pickImage(
      source: source,
      maxWidth: 1280,
      imageQuality: 85,
    );
    if (file == null) return;
    state = state.copyWith(
      pendingImages: [...state.pendingImages, file.path],
    );
  }

  void clearAttachment() {
    state = state.copyWith(clearAttachment: true);
  }

  void removePendingImage(String path) {
    state = state.copyWith(
      pendingImages: state.pendingImages.where((e) => e != path).toList(),
    );
  }

  Future<void> sendMessage(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty && state.pendingImages.isEmpty) return;
    if (!_llama.isModelLoaded) {
      state = state.copyWith(error: 'Сначала выберите и загрузите модель во вкладке «Модели».');
      return;
    }

    var session = state.activeSession;
    if (session == null) {
      await createNewChat();
      session = state.activeSession!;
    }

    final params = _ref.read(settingsProvider);
    var promptTextForModel = text;
    String? attachmentName;
    int? usedChunks;
    int? totalChunks;

    // Если прикреплён документ — подбираем релевантные чанки через BM25 в пределах 60% n_ctx
    final doc = state.attachedDocument;
    if (doc != null && doc.chunks.isNotEmpty) {
      final ragBudget = (params.nCtx * 0.55).floor();
      final retrieved = _bm25.retrieve(
        documentName: doc.name,
        chunks: doc.chunks,
        query: text,
        maxContextTokens: ragBudget,
      );
      attachmentName = doc.name;
      usedChunks = retrieved.usedChunksCount;
      totalChunks = retrieved.totalChunks;
      promptTextForModel = '${retrieved.formattedContext}\n\nВопрос: $text';
    }

    final userMsg = ChatMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}_u',
      chatId: session.id,
      role: 'user',
      content: text,
      imagePaths: state.pendingImages,
      attachmentName: attachmentName,
      usedChunksCount: usedChunks,
      totalChunks: totalChunks,
      createdAt: DateTime.now(),
    );

    final updatedTitle =
        state.messages.isEmpty && text.isNotEmpty
            ? (text.length > 36 ? '${text.substring(0, 36)}...' : text)
            : session.title;
    final updatedSession = ChatSession(
      id: session.id,
      title: updatedTitle,
      modelId: state.selectedModel?.id,
      createdAt: session.createdAt,
      updatedAt: DateTime.now(),
    );

    await _db.upsertChat(updatedSession);
    await _db.upsertMessage(userMsg);

    final assistantId = 'msg_${DateTime.now().millisecondsSinceEpoch + 1}_a';
    final assistantMsg = ChatMessage(
      id: assistantId,
      chatId: session.id,
      role: 'assistant',
      content: '',
      createdAt: DateTime.now(),
    );

    final imagesToSend = List<String>.from(state.pendingImages);

    state = state.copyWith(
      activeSession: updatedSession,
      messages: [...state.messages, userMsg, assistantMsg],
      pendingImages: const [],
      isGenerating: true,
      error: null,
    );

    await _runGeneration(
      assistantMsg: assistantMsg,
      lastUserOverridePrompt: promptTextForModel,
      imagePaths: imagesToSend,
    );
  }

  /// Перегенерация последнего ответа ассистента.
  Future<void> regenerateLastResponse() async {
    if (state.isGenerating || state.messages.isEmpty) return;
    final msgs = List<ChatMessage>.from(state.messages);
    if (msgs.last.role == 'assistant') {
      final removed = msgs.removeLast();
      await _db.deleteMessage(removed.id);
    }
    if (msgs.isEmpty) return;

    final assistantMsg = ChatMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}_a',
      chatId: state.activeSession!.id,
      role: 'assistant',
      content: '',
      createdAt: DateTime.now(),
    );

    state = state.copyWith(
      messages: [...msgs, assistantMsg],
      isGenerating: true,
      error: null,
    );

    await _runGeneration(
      assistantMsg: assistantMsg,
      imagePaths: msgs.last.imagePaths,
    );
  }

  Future<void> _runGeneration({
    required ChatMessage assistantMsg,
    String? lastUserOverridePrompt,
    List<String> imagePaths = const [],
  }) async {
    final params = _ref.read(settingsProvider);
    final msgsBeforeAssistant =
        state.messages.where((m) => m.id != assistantMsg.id).toList();

    final history = <PromptMessage>[];
    for (var i = 0; i < msgsBeforeAssistant.length; i++) {
      final m = msgsBeforeAssistant[i];
      final isLastUser =
          i == msgsBeforeAssistant.length - 1 && m.role == 'user';
      history.add(
        PromptMessage(
          role: m.role,
          content: isLastUser && lastUserOverridePrompt != null
              ? lastUserOverridePrompt
              : m.content,
        ),
      );
    }

    final buffer = StringBuffer();
    double lastTps = 0;
    int lastTokens = 0;

    await _genSub?.cancel();
    _genSub = _llama
        .generateResponse(
      params: params,
      history: history,
      imagePaths: imagePaths,
    )
        .listen(
      (event) {
        if (event.textChunk.isNotEmpty) {
          buffer.write(event.textChunk);
        }
        lastTps = event.tokensPerSecond;
        lastTokens = event.totalTokens;

        final updated = assistantMsg.copyWith(
          content: buffer.toString(),
          tokensPerSecond: lastTps,
          totalTokens: lastTokens,
        );

        state = state.copyWith(
          messages: [
            for (final m in state.messages)
              if (m.id == assistantMsg.id) updated else m,
          ],
          isGenerating: !event.isDone,
        );

        if (event.isDone) {
          _db.upsertMessage(updated);
        }
      },
      onError: (Object err) {
        state = state.copyWith(
          isGenerating: false,
          error: 'Ошибка генерации: $err',
        );
      },
      onDone: () {
        if (state.isGenerating) {
          state = state.copyWith(isGenerating: false);
        }
      },
    );
  }

  Future<void> stopGeneration() async {
    await _llama.stopGeneration();
    await _genSub?.cancel();
    state = state.copyWith(isGenerating: false);
    if (state.messages.isNotEmpty && state.messages.last.role == 'assistant') {
      await _db.upsertMessage(state.messages.last);
    }
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>(
  (ref) => ChatNotifier(ref),
);
