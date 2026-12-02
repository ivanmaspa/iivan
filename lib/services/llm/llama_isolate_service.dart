import 'dart:async';
import 'dart:io';

import 'package:iivan/core/utils/gguf_metadata.dart';
import 'package:iivan/data/models/generation_params.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:iivan/services/llm/chat_template_formatter.dart';
import 'package:llama_cpp_dart/llama_cpp_dart.dart';

class GenerationTokenEvent {
  final String textChunk;
  final int totalTokens;
  final double tokensPerSecond;
  final bool isDone;

  const GenerationTokenEvent({
    required this.textChunk,
    required this.totalTokens,
    required this.tokensPerSecond,
    this.isDone = false,
  });
}

/// Сервис локального инференса поверх llama.cpp в фоновом Isolate.
/// Оптимизирован под максимальный tok/s: use_mmap, GPU offload (Metal/Vulkan),
/// Flash Attention и фоновый Isolate без блокировки UI.
class LlamaIsolateService {
  LlamaParent? _llamaParent;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<CompletionEvent>? _completionSub;

  String? _loadedModelPath;
  String? _loadedMmprojPath;
  ChatTemplateType _detectedTemplate = ChatTemplateType.chatml;

  final GgufMetadataReader _metadataReader = GgufMetadataReader();
  final ChatTemplateFormatter _formatter = const ChatTemplateFormatter();

  bool get isModelLoaded => _llamaParent != null;
  String? get loadedModelPath => _loadedModelPath;
  ChatTemplateType get detectedTemplate => _detectedTemplate;

  /// Загружает модель (.gguf и опционально mmproj) в фоновый Isolate.
  Future<void> loadModel({
    required String modelPath,
    String? mmprojPath,
    required GenerationParams params,
  }) async {
    if (_loadedModelPath == modelPath &&
        _loadedMmprojPath == mmprojPath &&
        _llamaParent != null) {
      return;
    }

    await unloadModel();

    final headerInfo = await _metadataReader.inspectFile(modelPath);
    _detectedTemplate = headerInfo.detectedTemplate;

    final modelParams = ModelParams()
      ..nGpuLayers = params.nGpuLayers
      ..useMemorymap = params.useMmap;

    final contextParams = ContextParams()
      ..nCtx = params.nCtx
      ..nThreads = params.nThreads
      ..nThreadsBatch = params.nThreads
      ..nBatch = 512
      ..flashAttention = LlamaFlashAttnType.values.firstWhere(
        (e) => e.name
            .toLowerCase()
            .contains(params.flashAttention ? 'enabled' : 'disabled'),
        orElse: () => LlamaFlashAttnType.values.first,
      );

    final samplerParams = SamplerParams()
      ..temp = params.temperature
      ..topP = params.topP
      ..topK = params.topK
      ..penaltyRepeat = params.repeatPenalty;

    final loadCommand = LlamaLoad(
      path: modelPath,
      mmprojPath: mmprojPath,
      modelParams: modelParams,
      contextParams: contextParams,
      samplingParams: samplerParams,
    );

    final parent = LlamaParent(loadCommand);
    await parent.init();

    _llamaParent = parent;
    _loadedModelPath = modelPath;
    _loadedMmprojPath = mmprojPath;
  }

  /// Запускает потоковую генерацию ответа (текст + опциональные пути к изображениям).
  Stream<GenerationTokenEvent> generateResponse({
    required GenerationParams params,
    required List<PromptMessage> history,
    List<String> imagePaths = const [],
  }) {
    final parent = _llamaParent;
    if (parent == null) {
      throw StateError('Модель не загружена в память');
    }

    final effectiveTemplate = params.chatTemplate == ChatTemplateType.auto
        ? _detectedTemplate
        : params.chatTemplate;

    final formattedPrompt = _formatter.format(
      template: effectiveTemplate,
      systemPrompt: params.systemPrompt,
      history: history,
      suppressThinkTokens: params.suppressThinkTokens,
    );

    final controller = StreamController<GenerationTokenEvent>();
    final stopwatch = Stopwatch()..start();
    var tokenCount = 0;

    _tokenSub?.cancel();
    _completionSub?.cancel();

    _tokenSub = parent.stream.listen(
      (chunk) {
        if (controller.isClosed) return;
        tokenCount++;
        final elapsedSec = stopwatch.elapsedMilliseconds / 1000.0;
        final tps = elapsedSec > 0.05 ? tokenCount / elapsedSec : 0.0;

        controller.add(
          GenerationTokenEvent(
            textChunk: chunk,
            totalTokens: tokenCount,
            tokensPerSecond: tps,
            isDone: false,
          ),
        );
      },
      onError: (Object error, StackTrace st) {
        if (!controller.isClosed) {
          controller.addError(error, st);
          controller.close();
        }
      },
    );

    _completionSub = parent.completions.listen((event) {
      if (!controller.isClosed) {
        final elapsedSec = stopwatch.elapsedMilliseconds / 1000.0;
        final tps = elapsedSec > 0.05 ? tokenCount / elapsedSec : 0.0;
        controller.add(
          GenerationTokenEvent(
            textChunk: '',
            totalTokens: tokenCount,
            tokensPerSecond: tps,
            isDone: true,
          ),
        );
        controller.close();
      }
    });

    if (imagePaths.isNotEmpty) {
      final inputs = imagePaths.map((p) => LlamaImage.fromFile(File(p))).toList();
      parent.sendPromptWithImages(formattedPrompt, inputs);
    } else {
      parent.sendPrompt(formattedPrompt);
    }

    return controller.stream;
  }

  /// Мгновенная остановка текущей генерации (кнопка «Стоп»).
  Future<void> stopGeneration() async {
    await _llamaParent?.stop();
  }

  /// Полная выгрузка модели и освобождение памяти.
  Future<void> unloadModel() async {
    await _tokenSub?.cancel();
    await _completionSub?.cancel();
    _tokenSub = null;
    _completionSub = null;
    await _llamaParent?.dispose();
    _llamaParent = null;
    _loadedModelPath = null;
    _loadedMmprojPath = null;
  }
}
