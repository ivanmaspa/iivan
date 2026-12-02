import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iivan/core/constants/app_constants.dart';
import 'package:iivan/core/constants/presets.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:iivan/presentation/providers/settings_provider.dart';
import 'package:iivan/presentation/widgets/liquid_glass.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _promptController;

  @override
  void initState() {
    super.initState();
    _promptController = TextEditingController(
      text: ref.read(settingsProvider).systemPrompt,
    );
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final params = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text(
          'Движок ИИван',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 100),
        children: [
          LiquidGlassContainer(
            padding: const EdgeInsets.all(14),
            borderRadius: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Быстрые пресеты System Prompt',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppPresets.systemPrompts.map((preset) {
                    return LiquidGlassPill(
                      onTap: () {
                        _promptController.text = preset.prompt;
                        notifier.applyPreset(preset);
                      },
                      child: Text(
                        preset.title,
                        style: const TextStyle(fontSize: 12),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _promptController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'System Prompt (без цензуры)',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) =>
                      notifier.update(params.copyWith(systemPrompt: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LiquidGlassContainer(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            borderRadius: 20,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Подавлять <think> (быстрый DeepSeek-R1)'),
                  subtitle: const Text(
                    'Пропускает блок долгих рассуждений ради мгновенного ответа',
                  ),
                  value: params.suppressThinkTokens,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(suppressThinkTokens: v)),
                ),
                SwitchListTile(
                  title: const Text('use_mmap (экономия RAM / защита от Jetsam)'),
                  value: params.useMmap,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(useMmap: v)),
                ),
                SwitchListTile(
                  title: const Text('Flash Attention (ускорение контекста)'),
                  value: params.flashAttention,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(flashAttention: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LiquidGlassContainer(
            padding: const EdgeInsets.all(14),
            borderRadius: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<ChatTemplateType>(
                  value: params.chatTemplate,
                  decoration: const InputDecoration(
                    labelText: 'Chat Template',
                    border: OutlineInputBorder(),
                  ),
                  items: ChatTemplateType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.name.toUpperCase()),
                        ),
                      )
                      .toList(),
                  onChanged: (t) {
                    if (t != null) {
                      notifier.update(params.copyWith(chatTemplate: t));
                    }
                  },
                ),
                const SizedBox(height: 14),
                _slider(
                  label: 'Temperature: ${params.temperature.toStringAsFixed(2)}',
                  value: params.temperature,
                  min: 0.0,
                  max: 2.0,
                  divisions: 40,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(temperature: v)),
                ),
                _slider(
                  label: 'Top-P: ${params.topP.toStringAsFixed(2)}',
                  value: params.topP,
                  min: 0.05,
                  max: 1.0,
                  divisions: 19,
                  onChanged: (v) => notifier.update(params.copyWith(topP: v)),
                ),
                _slider(
                  label: 'Top-K: ${params.topK}',
                  value: params.topK.toDouble(),
                  min: 1,
                  max: 100,
                  divisions: 99,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(topK: v.round())),
                ),
                _slider(
                  label:
                      'Repeat Penalty: ${params.repeatPenalty.toStringAsFixed(2)}',
                  value: params.repeatPenalty,
                  min: 1.0,
                  max: 1.5,
                  divisions: 50,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(repeatPenalty: v)),
                ),
                _slider(
                  label: 'Context Size (n_ctx): ${params.nCtx}',
                  value: params.nCtx.toDouble(),
                  min: AppConstants.minContextSize.toDouble(),
                  max: AppConstants.maxContextSize.toDouble(),
                  divisions: 7,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(nCtx: v.round())),
                ),
                _slider(
                  label: 'CPU Threads (n_threads): ${params.nThreads}',
                  value: params.nThreads.toDouble(),
                  min: 1,
                  max: 12,
                  divisions: 11,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(nThreads: v.round())),
                ),
                _slider(
                  label:
                      'GPU Layers (n_gpu_layers): ${params.nGpuLayers == -1 ? "AUTO (-1 / Max)" : params.nGpuLayers}',
                  value: params.nGpuLayers.toDouble(),
                  min: -1,
                  max: 64,
                  divisions: 65,
                  onChanged: (v) =>
                      notifier.update(params.copyWith(nGpuLayers: v.round())),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _slider({
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13)),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
