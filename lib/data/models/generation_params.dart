import 'package:iivan/core/constants/app_constants.dart';
import 'package:iivan/core/constants/presets.dart';
import 'package:iivan/data/models/local_model.dart';

/// Параметры генерации и движка llama.cpp (настраиваются в UI).
class GenerationParams {
  final String systemPrompt;
  final double temperature;
  final double topP;
  final int topK;
  final double repeatPenalty;
  final int nCtx;
  final int nThreads;
  final int nGpuLayers; // -1 = максимум слоёв на GPU (Metal / Vulkan)
  final bool useMmap;
  final bool flashAttention;
  final int maxTokens;
  final ChatTemplateType chatTemplate;
  final bool suppressThinkTokens;

  const GenerationParams({
    required this.systemPrompt,
    this.temperature = 0.7,
    this.topP = 0.9,
    this.topK = 40,
    this.repeatPenalty = 1.1,
    this.nCtx = AppConstants.defaultContextSize,
    required this.nThreads,
    this.nGpuLayers = -1,
    this.useMmap = true,
    this.flashAttention = true,
    this.maxTokens = 2048,
    this.chatTemplate = ChatTemplateType.auto,
    this.suppressThinkTokens = false,
  });

  factory GenerationParams.defaults() {
    return GenerationParams(
      systemPrompt: AppPresets.systemPrompts.first.prompt,
      nThreads: AppConstants.defaultThreads,
    );
  }

  GenerationParams copyWith({
    String? systemPrompt,
    double? temperature,
    double? topP,
    int? topK,
    double? repeatPenalty,
    int? nCtx,
    int? nThreads,
    int? nGpuLayers,
    bool? useMmap,
    bool? flashAttention,
    int? maxTokens,
    ChatTemplateType? chatTemplate,
    bool? suppressThinkTokens,
  }) {
    return GenerationParams(
      systemPrompt: systemPrompt ?? this.systemPrompt,
      temperature: temperature ?? this.temperature,
      topP: topP ?? this.topP,
      topK: topK ?? this.topK,
      repeatPenalty: repeatPenalty ?? this.repeatPenalty,
      nCtx: nCtx ?? this.nCtx,
      nThreads: nThreads ?? this.nThreads,
      nGpuLayers: nGpuLayers ?? this.nGpuLayers,
      useMmap: useMmap ?? this.useMmap,
      flashAttention: flashAttention ?? this.flashAttention,
      maxTokens: maxTokens ?? this.maxTokens,
      chatTemplate: chatTemplate ?? this.chatTemplate,
      suppressThinkTokens: suppressThinkTokens ?? this.suppressThinkTokens,
    );
  }
}
