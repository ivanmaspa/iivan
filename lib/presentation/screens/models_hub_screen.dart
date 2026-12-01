import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iivan/core/constants/presets.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:iivan/presentation/providers/chat_provider.dart';
import 'package:iivan/presentation/providers/download_provider.dart';
import 'package:iivan/presentation/widgets/ram_warning_dialog.dart';
import 'package:iivan/services/downloader/download_manager.dart';
import 'package:iivan/services/downloader/huggingface_service.dart';

class ModelsHubScreen extends ConsumerStatefulWidget {
  const ModelsHubScreen({super.key});

  @override
  ConsumerState<ModelsHubScreen> createState() => _ModelsHubScreenState();
}

class _ModelsHubScreenState extends ConsumerState<ModelsHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController =
      TextEditingController(text: 'abliterated gguf');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _activateModel(LocalModel model) async {
    final chatNotifier = ref.read(chatProvider.notifier);
    final check = await chatNotifier.checkModelMemory(model);
    if (!mounted) return;
    final ok = await showRamWarningDialog(context, check);
    if (ok) {
      await chatNotifier.loadModel(model);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Модель «${model.name}» загружена')),
        );
      }
    }
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '—';
    final gb = bytes / (1024 * 1024 * 1024);
    if (gb >= 1.0) return '${gb.toStringAsFixed(2)} ГБ';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(0)} МБ';
  }

  Future<void> _openRepoFilesDialog(String repoId) async {
    final hubNotifier = ref.read(modelsHubProvider.notifier);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final files = await hubNotifier.hfService.getRepoGgufFiles(repoId);
      if (!mounted) return;
      Navigator.pop(context);

      final mainFiles = files.where((f) => !f.isMmproj).toList();
      final mmprojFiles = files.where((f) => f.isMmproj).toList();
      final defaultMmproj = mmprojFiles.isNotEmpty ? mmprojFiles.first : null;

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          builder: (_, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  repoId,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (defaultMmproj != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Найден mmproj: ${defaultMmproj.fileName} (${_formatSize(defaultMmproj.sizeBytes)}) — скачается автоматически',
                    style: const TextStyle(fontSize: 12, color: Colors.tealAccent),
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  itemCount: mainFiles.length,
                  itemBuilder: (_, idx) {
                    final f = mainFiles[idx];
                    return ListTile(
                      title: Text(f.fileName, style: const TextStyle(fontSize: 13)),
                      subtitle: Text(_formatSize(f.sizeBytes)),
                      trailing: IconButton(
                        icon: const Icon(Icons.download),
                        onPressed: () {
                          final model = hubNotifier.hfService.buildLocalModelFromHf(
                            repoId: repoId,
                            mainFile: f,
                            mmprojFile: defaultMmproj,
                          );
                          Navigator.pop(ctx);
                          hubNotifier.startDownload(model);
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hubState = ref.watch(modelsHubProvider);
    final hubNotifier = ref.read(modelsHubProvider.notifier);
    final activeModelId = ref.watch(chatProvider).selectedModel?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Модели (GGUF + mmproj)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: 'Импорт .gguf с устройства',
            onPressed: hubNotifier.importLocalGguf,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Быстрые без цензуры'),
            Tab(text: 'Поиск Hugging Face'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Вкладка 1: Скачанные + быстрые модели без цензуры
          ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (hubState.downloadedModels.isNotEmpty) ...[
                const Text(
                  'Установленные на устройстве',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                ...hubState.downloadedModels.map((m) {
                  final isActive = m.id == activeModelId;
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        m.isVision ? Icons.visibility : Icons.bolt,
                        color: isActive ? Colors.tealAccent : null,
                      ),
                      title: Text(m.name),
                      subtitle: Text(
                        '${_formatSize(m.totalSizeBytes)} • ${m.quant}'
                        '${m.isUncensored ? ' • Без цензуры' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FilledButton.tonal(
                            onPressed: () => _activateModel(m),
                            child: Text(isActive ? 'Активна' : 'Загрузить'),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => hubNotifier.deleteModel(m),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const Divider(height: 24),
              ],
              const Text(
                'Быстрые модели без цензуры (Q4_K_M)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 8),
              ...AppPresets.quickUncensoredModels.map((model) {
                final progress = hubState.activeDownloads[model.id];
                final isInstalled = hubState.downloadedModels
                    .any((d) => d.id == model.id || d.fileName == model.fileName);

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                model.name,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (model.isUncensored)
                              const Chip(
                                label: Text('RAW', style: TextStyle(fontSize: 10)),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          model.description,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        if (progress != null) ...[
                          LinearProgressIndicator(value: progress.progress),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${(progress.progress * 100).toStringAsFixed(1)}% '
                                '(${_formatSize(progress.downloadedBytes)} / ${_formatSize(progress.totalBytes)}) '
                                '• ${(progress.speedBytesPerSec / (1024 * 1024)).toStringAsFixed(1)} МБ/с',
                                style: const TextStyle(fontSize: 11),
                              ),
                              if (progress.status == DownloadStatus.downloading)
                                TextButton(
                                  onPressed: () =>
                                      hubNotifier.pauseDownload(model.id),
                                  child: const Text('Пауза'),
                                )
                              else
                                TextButton(
                                  onPressed: () =>
                                      hubNotifier.startDownload(model),
                                  child: const Text('Докачать'),
                                ),
                            ],
                          ),
                        ] else
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Размер: ${_formatSize(model.totalSizeBytes)}',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              if (isInstalled)
                                const Text(
                                  'Установлена',
                                  style: TextStyle(color: Colors.tealAccent),
                                )
                              else
                                FilledButton.icon(
                                  icon: const Icon(Icons.download, size: 18),
                                  label: const Text('Скачать'),
                                  onPressed: () =>
                                      hubNotifier.startDownload(model),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),

          // Вкладка 2: Поиск по Hugging Face
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        decoration: const InputDecoration(
                          hintText: 'Поиск GGUF (например, qwen abliterated)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onSubmitted: (q) => hubNotifier.searchHuggingFace(q),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => hubNotifier
                          .searchHuggingFace(_searchController.text),
                      child: const Text('Найти'),
                    ),
                  ],
                ),
              ),
              if (hubState.isSearching)
                const LinearProgressIndicator(),
              if (hubState.searchError != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    hubState.searchError!,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  itemCount: hubState.searchResults.length,
                  itemBuilder: (_, idx) {
                    final HfModelSearchResult item =
                        hubState.searchResults[idx];
                    return ListTile(
                      title: Text(item.repoId),
                      subtitle: Text(
                        'Скачиваний: ${item.downloads} • Лайков: ${item.likes}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openRepoFilesDialog(item.repoId),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
