import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iivan/core/constants/app_constants.dart';
import 'package:iivan/core/constants/presets.dart';
import 'package:iivan/data/models/generation_params.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsNotifier extends StateNotifier<GenerationParams> {
  SettingsNotifier() : super(GenerationParams.defaults()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = state.copyWith(
      systemPrompt: prefs.getString('systemPrompt') ?? state.systemPrompt,
      temperature: prefs.getDouble('temperature') ?? state.temperature,
      topP: prefs.getDouble('topP') ?? state.topP,
      topK: prefs.getInt('topK') ?? state.topK,
      repeatPenalty: prefs.getDouble('repeatPenalty') ?? state.repeatPenalty,
      nCtx: (prefs.getInt('nCtx') ?? state.nCtx)
          .clamp(AppConstants.minContextSize, AppConstants.maxContextSize),
      nThreads: prefs.getInt('nThreads') ?? state.nThreads,
      nGpuLayers: prefs.getInt('nGpuLayers') ?? state.nGpuLayers,
      useMmap: prefs.getBool('useMmap') ?? true,
      flashAttention: prefs.getBool('flashAttention') ?? true,
      suppressThinkTokens: prefs.getBool('suppressThinkTokens') ?? false,
      chatTemplate: ChatTemplateType.values.firstWhere(
        (e) => e.name == prefs.getString('chatTemplate'),
        orElse: () => ChatTemplateType.auto,
      ),
    );
  }

  Future<void> update(GenerationParams next) async {
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('systemPrompt', next.systemPrompt);
    await prefs.setDouble('temperature', next.temperature);
    await prefs.setDouble('topP', next.topP);
    await prefs.setInt('topK', next.topK);
    await prefs.setDouble('repeatPenalty', next.repeatPenalty);
    await prefs.setInt('nCtx', next.nCtx);
    await prefs.setInt('nThreads', next.nThreads);
    await prefs.setInt('nGpuLayers', next.nGpuLayers);
    await prefs.setBool('useMmap', next.useMmap);
    await prefs.setBool('flashAttention', next.flashAttention);
    await prefs.setBool('suppressThinkTokens', next.suppressThinkTokens);
    await prefs.setString('chatTemplate', next.chatTemplate.name);
  }

  Future<void> applyPreset(SystemPromptPreset preset) async {
    await update(
      state.copyWith(
        systemPrompt: preset.prompt,
        suppressThinkTokens: preset.suppressThink,
      ),
    );
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, GenerationParams>(
  (ref) => SettingsNotifier(),
);
