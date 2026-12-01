import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iivan/data/database/chat_database.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:iivan/services/downloader/download_manager.dart';
import 'package:iivan/services/downloader/huggingface_service.dart';
import 'package:path/path.dart' as p;

class ModelsHubState {
  final List<LocalModel> downloadedModels;
  final Map<String, DownloadProgress> activeDownloads;
  final List<HfModelSearchResult> searchResults;
  final bool isSearching;
  final String? searchError;

  const ModelsHubState({
    this.downloadedModels = const [],
    this.activeDownloads = const {},
    this.searchResults = const [],
    this.isSearching = false,
    this.searchError,
  });

  ModelsHubState copyWith({
    List<LocalModel>? downloadedModels,
    Map<String, DownloadProgress>? activeDownloads,
    List<HfModelSearchResult>? searchResults,
    bool? isSearching,
    String? searchError,
  }) {
    return ModelsHubState(
      downloadedModels: downloadedModels ?? this.downloadedModels,
      activeDownloads: activeDownloads ?? this.activeDownloads,
      searchResults: searchResults ?? this.searchResults,
      isSearching: isSearching ?? this.isSearching,
      searchError: searchError,
    );
  }
}

class ModelsHubNotifier extends StateNotifier<ModelsHubState> {
  final ResumableDownloadManager _downloadManager = ResumableDownloadManager();
  final HuggingFaceService _hfService = HuggingFaceService();
  final ChatDatabase _db = ChatDatabase.instance;

  ModelsHubNotifier() : super(const ModelsHubState()) {
    refreshDownloadedModels();
  }

  HuggingFaceService get hfService => _hfService;

  Future<void> refreshDownloadedModels() async {
    final models = await _db.getDownloadedModels();
    // Фильтруем удалённые с диска файлы
    final existing = <LocalModel>[];
    for (final m in models) {
      if (m.localPath != null && await File(m.localPath!).exists()) {
        existing.add(m);
      }
    }
    state = state.copyWith(downloadedModels: existing);
  }

  Future<void> searchHuggingFace(String query) async {
    state = state.copyWith(isSearching: true, searchError: null);
    try {
      final results = await _hfService.searchGgufModels(query);
      state = state.copyWith(searchResults: results, isSearching: false);
    } catch (e) {
      state = state.copyWith(isSearching: false, searchError: e.toString());
    }
  }

  /// Скачивает модель (.gguf и опциональный mmproj) с поддержкой докачки (HTTP Range).
  Future<void> startDownload(LocalModel model) async {
    String? mainPath;
    String? mmprojPath;

    // 1. Основной GGUF
    await for (final progress in _downloadManager.downloadWithResume(
      taskId: model.id,
      url: model.downloadUrl,
      fileName: model.fileName,
      expectedTotalBytes: model.sizeBytes,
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

    // 2. Опциональный mmproj (для Vision-моделей)
    if (mainPath != null && model.mmprojDownloadUrl != null && model.mmprojFileName != null) {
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
      final saved = model.copyWith(
        localPath: mainPath,
        mmprojLocalPath: mmprojPath,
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

  /// Импорт локального `.gguf` файла прямо из «Файлов» телефона.
  Future<LocalModel?> importLocalGguf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.first;
    final path = file.path;
    if (path == null || !path.toLowerCase().endsWith('.gguf')) return null;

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
