import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:iivan/presentation/providers/chat_provider.dart';
import 'package:iivan/presentation/providers/download_provider.dart';
import 'package:iivan/presentation/widgets/liquid_glass.dart';
import 'package:iivan/presentation/widgets/ram_warning_dialog.dart';
import 'package:iivan/services/downloader/download_manager.dart';
import 'package:iivan/services/downloader/huggingface_service.dart';

class ModelsHubScreen extends ConsumerStatefulWidget {
  const ModelsHubScreen({super.key});

  @override
  ConsumerState<ModelsHubScreen> createState() => _ModelsHubScreenState();
}

class _ModelsHubScreenState extends ConsumerState<ModelsHubScreen> {
  final TextEditingController _searchController = TextEditingController();

  static const List<String> _trustedAuthors = [
    'bartowski',
    'huihui-ai',
    'mlabonne',
    'unsloth',
    'cognitivecomputations',
    'NousResearch',
    'ggml-org',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _activateModel(LocalModel model) async {
    final chatNotifier = ref.read(chatProvider.notifier);
    final check = await chatNotifier.checkModelMemory(model);
    if (!mounted) return;
    final ok = await showRamWarningDialog(context, check);
    if (ok) {
      final loaded = await chatNotifier.loadModel(model);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              loaded
                  ? 'Модель «${model.name}» загружена'
                  : chatNotifier.state.error ?? 'Не удалось загрузить модель',
            ),
          ),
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

  Future<void> _showDirectUrlDialog() async {
    final controller = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Скачать по прямой ссылке (.gguf)'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'https://huggingface.co/.../resolve/main/model.gguf',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Скачать'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (url != null && url.startsWith('http')) {
      final hubNotifier = ref.read(modelsHubProvider.notifier);
      final model = hubNotifier.hfService.buildFromDirectUrl(url);
      await hubNotifier.startDownload(model, directUrl: url);
    }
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
        backgroundColor: const Color(0xFF0C1424).withOpacity(0.95),
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (_, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  repoId,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              if (defaultMmproj != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'Найден mmproj: ${defaultMmproj.fileName} (${_formatSize(defaultMmproj.sizeBytes)}) — скачается автоматически',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF7CF7FF),
                    ),
                  ),
                ),
              if (mainFiles.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('В корне репозитория нет .gguf файлов.'),
                )
              else
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: mainFiles.length,
                    itemBuilder: (_, idx) {
                      final f = mainFiles[idx];
                      final isQ4 = f.fileName.toUpperCase().contains('Q4_K_M');
                      return ListTile(
                        title: Text(
                          f.fileName,
                          style: const TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          '${_formatSize(f.sizeBytes)}${isQ4 ? ' • Рекомендуется для телефона' : ''}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.download_rounded,
                            color: Color(0xFF7CF7FF),
                          ),
                          onPressed: () {
                            final model =
                                hubNotifier.hfService.buildLocalModelFromHf(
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
    ref.listen<ModelsHubState>(modelsHubProvider, (_, next) {
      final error = next.downloadError;
      if (error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error)),
        );
      }
    });
    final hubState = ref.watch(modelsHubProvider);
    final hubNotifier = ref.read(modelsHubProvider.notifier);
    final activeModelId = ref.watch(chatProvider).selectedModel?.id;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text(
          'Каталог моделей (GGUF)',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.link_rounded),
            tooltip: 'Скачать по прямой ссылке .gguf',
            onPressed: _showDirectUrlDialog,
          ),
          IconButton(
            icon: const Icon(Icons.folder_open_rounded),
            tooltip: 'Импорт .gguf с устройства',
            onPressed: hubNotifier.importLocalGguf,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
        children: [
          // Установленные модели
          if (hubState.downloadedModels.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                'Установлены на устройстве',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
            ...hubState.downloadedModels.map((m) {
              final isActive = m.id == activeModelId;
              return LiquidGlassContainer(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                borderRadius: 18,
                tintColor: isActive ? const Color(0xFF00D2FF) : Colors.white,
                child: Row(
                  children: [
                    Icon(
                      m.isVision ? Icons.visibility : Icons.bolt,
                      color: isActive ? const Color(0xFF7CF7FF) : Colors.white70,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${_formatSize(m.totalSizeBytes)} • ${m.quant}${m.isUncensored ? ' • Без цензуры' : ''}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                    LiquidGlassPill(
                      selected: isActive,
                      onTap: () => _activateModel(m),
                      child: Text(
                        isActive ? 'Активна' : 'Загрузить',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () => hubNotifier.deleteModel(m),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
          ],

          // Активные загрузки (HTTP Range)
          if (hubState.activeDownloads.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                'Активные загрузки',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
            ...hubState.activeDownloads.entries.map((entry) {
              final progress = entry.value;
              return LiquidGlassContainer(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                borderRadius: 18,
                tintColor: const Color(0xFF00D2FF),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.key,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: progress.progress),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${(progress.progress * 100).toStringAsFixed(1)}% • '
                          '${_formatSize(progress.downloadedBytes)} / ${_formatSize(progress.totalBytes)} • '
                          '${(progress.speedBytesPerSec / (1024 * 1024)).toStringAsFixed(1)} МБ/с',
                          style: const TextStyle(fontSize: 11),
                        ),
                        if (progress.status == DownloadStatus.downloading)
                          TextButton(
                            onPressed: () =>
                                hubNotifier.pauseDownload(entry.key),
                            child: const Text('Пауза'),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
          ],

          // Поисковая строка Hugging Face (Liquid Glass)
          LiquidGlassContainer(
            borderRadius: 999,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 20, color: Colors.white70),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Поиск по всему Hugging Face (GGUF)...',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onSubmitted: hubNotifier.searchHuggingFace,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                  onPressed: () =>
                      hubNotifier.searchHuggingFace(_searchController.text),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Живые категории моделей
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: HfCatalogCategory.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final cat = HfCatalogCategory.values[idx];
                final selected =
                    _searchController.text.trim().isEmpty &&
                    hubState.selectedCategory == cat;
                return LiquidGlassPill(
                  selected: selected,
                  onTap: () {
                    _searchController.clear();
                    hubNotifier.loadCategory(cat);
                  },
                  child: Text(cat.label, style: const TextStyle(fontSize: 12)),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          // Быстрые проверенные авторы GGUF
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _trustedAuthors.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, idx) {
                final author = _trustedAuthors[idx];
                return LiquidGlassPill(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  onTap: () {
                    _searchController.text = author;
                    hubNotifier.searchHuggingFace(author);
                  },
                  child: Text(
                    '@$author',
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          if (hubState.isSearching)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (hubState.searchError != null)
            LiquidGlassContainer(
              padding: const EdgeInsets.all(14),
              tintColor: Colors.redAccent,
              child: Text(
                'Ошибка загрузки каталога: ${hubState.searchError}',
                style: const TextStyle(fontSize: 12),
              ),
            )
          else
            ...hubState.catalogResults.map((item) {
              return LiquidGlassContainer(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                borderRadius: 18,
                tintColor:
                    item.isUncensored ? const Color(0xFF00FFA3) : Colors.white,
                child: InkWell(
                  onTap: () => _openRepoFilesDialog(item.repoId),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.repoId,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Скачиваний: ${item.downloads} • Лайков: ${item.likes}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white60,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (item.isUncensored)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: const Color(0xFF00FFA3).withOpacity(0.18),
                            border: Border.all(
                              color: const Color(0xFF00FFA3).withOpacity(0.5),
                            ),
                          ),
                          child: const Text(
                            'RAW',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF7CFFB2),
                            ),
                          ),
                        ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
