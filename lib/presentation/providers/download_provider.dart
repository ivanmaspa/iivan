import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iivan/core/utils/gguf_metadata.dart';
import 'package:iivan/data/database/chat_database.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:iivan/services/downloader/download_manager.dart';
import 'package:iivan/services/downloader/huggingface_service.dart';
import 'package:path/path.dart' as p;

class ModelsHubState {
  final List<LocalModel> downloadedModels;
  final Map<String, DownloadProgress> activeDownloads;
  final List<HfModelSearchResult> catalogResults;
  final HfCatalogCategory selectedCategory;
  final bool isSearching;
  final String? searchError;
  final String? downloadError;

  const ModelsHubState({
    this.downloadedModels = const [],
    this.activeDownloads = const {},
    this.catalogResults = const [],
    this.selectedCategory = HfCatalogCategory.uncensored,
    this.isSearching = false,
    this.searchError,
    this.downloadError,
  });

  ModelsHubState copyWith({
    List<LocalModel>? downloadedModels,
    Map<String, DownloadProgress>? activeDownloads,
    List<HfModelSearchResult>? catalogResults,
    HfCatalogCategory? selectedCategory,
    bool? isSearching,
    String? searchError,
    String? downloadError,
    bool clearDownloadError = false,
  }) {
    return ModelsHubState(
      downloadedModels: downloadedModels ?? this.downloadedModels,
      activeDownloads: activeDownloads ?? this.activeDownloads,
      catalogResults: catalogResults ?? this.catalogResults,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      isSearching: isSearching ?? this.isSearching,
      searchError: searchError,
      downloadError: clearDownloadError ? null : downloadError,
    );
  }
}

class ModelsHubNotifier extends StateNotifier<ModelsHubState> {
  final ResumableDownloadManager _downloadManager = ResumableDownloadManager();
  final HuggingFaceService _hfService = HuggingFaceService();
  final ChatDatabase _db = ChatDatabase.instance;

  ModelsHubNotifier() : super(const ModelsHubState()) {
    refreshDownloadedModels();
    loadCategory(HfCatalogCategory.uncensored);
  }

  HuggingFaceService get hfService => _hfService;

  Future<void> refreshDownloadedModels() async {
    final models = await _db.getDownloadedModels();
    final existing = <LocalModel>[];
    for (final m in models) {
      if (m.localPath != null && await File(m.localPath!).exists()) {
        existing.add(m);
      }
    }
    state = state.copyWith(downloadedModels: existing);
  }

  Future<void> loadCategory(HfCatalogCategory category) async {
    state = state.copyWith(
      selectedCategory: category,
      isSearching: true,
      searchError: null,
    );
    try {
      final results = await _hfService.fetchCategoryCatalog(category);
      state = state.copyWith(catalogResults: results, isSearching: false);
    } catch (e) {
      state = state.copyWith(isSearching: false, searchError: e.toString());
    }
  }

  Future<void> searchHuggingFace(String query) async {
    if (query.trim().isEmpty) {
      await loadCategory(state.selectedCategory);
      return;
    }
    state = state.copyWith(isSearching: true, searchError: null);
    try {
      final results = await _hfService.searchGgufModels(query);
      state = state.copyWith(catalogResults: results, isSearching: false);
    } catch (e) {
      state = state.copyWith(isSearching: false, searchError: e.toString());
    }
  }

  /// Скачивает модель по прямой ссылке или с Hugging Face с поддержкой докачки (HTTP Range).
  Future<void> startDownload(LocalModel model, {String? directUrl}) async {
    state = state.copyWith(clearDownloadError: true);
    String? mainPath;
    String? mmprojPath;
    final url = directUrl ?? model.downloadUrl;

    await for (final progress in _downloadManager.downloadWithResume(
      taskId: model.id,
      url: url,
      fileName: model.fileName,
      expectedTotalBytes: model.sizeBytes > 0 ? model.sizeBytes : null,
    )) {
      final updatedMap = Map<String, DownloadProgress>.from(state.activeDownloads)
        ..[model.id] = progress;
      state = state.copyWith(activeDownloads: updatedMap);

      if (progress.status == DownloadStatus.completed) {
        mainPath = progress.filePath;
      } else if (progress.status == DownloadStatus.paused ||
          progress.status == DownloadStatus.failed) {
        return;
      }
    }

    if (mainPath != null &&
        directUrl == null &&
        model.mmprojDownloadUrl != null &&
        model.mmprojFileName != null) {
      await for (final progress in _downloadManager.downloadWithResume(
        taskId: model.id,
        url: model.mmprojDownloadUrl!,
        fileName: model.mmprojFileName!,
        expectedTotalBytes: model.mmprojSizeBytes,
      )) {
        final updatedMap =
            Map<String, DownloadProgress>.from(state.activeDownloads)
              ..[model.id] = progress;
        state = state.copyWith(activeDownloads: updatedMap);

        if (progress.status == DownloadStatus.completed) {
          mmprojPath = progress.filePath;
        } else if (progress.status == DownloadStatus.paused ||
            progress.status == DownloadStatus.failed) {
          return;
        }
      }
    }

    if (mainPath != null) {
      // Проверяем GGUF до сохранения в базу: LoRA, mmproj, сплиты и
      // неподдерживаемые архитектуры не должны попадать в список моделей.
      final header = await GgufMetadataReader().inspectFile(
        mainPath,
        fileName: model.fileName,
      );
      if (!header.isLoadableModel) {
        await _downloadManager.deleteModelFile(model.fileName);
        if (mmprojPath != null && model.mmprojFileName != null) {
          await _downloadManager.deleteModelFile(model.mmprojFileName!);
        }
        final updatedMap =
            Map<String, DownloadProgress>.from(state.activeDownloads)
              ..remove(model.id);
        state = state.copyWith(
          activeDownloads: updatedMap,
          downloadError: '${model.fileName}: ${header.validationError}',
        );
        return;
      }

      final actualSize = await File(mainPath).length();
      final saved = model.copyWith(
        localPath: mainPath,
        mmprojLocalPath: mmprojPath,
        sizeBytes: actualSize,
      );
      await _db.upsertModel(saved);
      final updatedMap = Map<String, DownloadProgress>.from(state.activeDownloads)
        ..remove(model.id);
      state = state.copyWith(activeDownloads: updatedMap);
      await refreshDownloadedModels();
    }
  }

  void pauseDownload(String modelId) {
    _downloadManager.pauseDownload(modelId);
  }

  Future<LocalModel?> importLocalGguf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;

    final path = result.files.first.path;
    if (path == null || !path.toLowerCase().endsWith('.gguf')) return null;

    final header = await GgufMetadataReader().inspectFile(path);
    if (!header.isLoadableModel) {
      state = state.copyWith(
        downloadError: '${p.basename(path)}: ${header.validationError}',
      );
      return null;
    }

    final size = await File(path).length();
    final name = p.basenameWithoutExtension(path);
    final imported = LocalModel(
      id: 'local_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      repoId: 'local',
      fileName: p.basename(path),
      localPath: path,
      sizeBytes: size,
      isUncensored: name.toLowerCase().contains('abliterated') ||
          name.toLowerCase().contains('uncensored'),
      description: 'Импортировано с устройства',
    );

    await _db.upsertModel(imported);
    await refreshDownloadedModels();
    return imported;
  }

  Future<void> deleteModel(LocalModel model) async {
    if (model.repoId != 'local') {
      await _downloadManager.deleteModelFile(model.fileName);
      if (model.mmprojFileName != null) {
        await _downloadManager.deleteModelFile(model.mmprojFileName!);
      }
    }
    await _db.deleteModel(model.id);
    await refreshDownloadedModels();
  }
}

final modelsHubProvider =
    StateNotifierProvider<ModelsHubNotifier, ModelsHubState>(
  (ref) => ModelsHubNotifier(),
);
