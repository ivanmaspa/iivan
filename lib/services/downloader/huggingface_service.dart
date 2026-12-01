import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:iivan/data/models/local_model.dart';

class HfRepoFile {
  final String fileName;
  final int sizeBytes;
  final bool isMmproj;

  const HfRepoFile({
    required this.fileName,
    required this.sizeBytes,
    required this.isMmproj,
  });
}

class HfModelSearchResult {
  final String repoId;
  final int downloads;
  final int likes;
  final List<String> tags;

  const HfModelSearchResult({
    required this.repoId,
    required this.downloads,
    required this.likes,
    required this.tags,
  });
}

/// Клиент Hugging Face Hub API для поиска GGUF-моделей и mmproj-проекторов.
class HuggingFaceService {
  static const String _baseUrl = 'https://huggingface.co/api';
  final http.Client _client;

  HuggingFaceService({http.Client? client}) : _client = client ?? http.Client();

  /// Поиск GGUF-репозиториев на Hugging Face.
  Future<List<HfModelSearchResult>> searchGgufModels(
    String query, {
    int limit = 25,
  }) async {
    final cleanQuery = query.trim();
    final uri = Uri.parse('$_baseUrl/models').replace(
      queryParameters: {
        if (cleanQuery.isNotEmpty) 'search': cleanQuery,
        'filter': 'gguf',
        'sort': 'downloads',
        'direction': '-1',
        'limit': '$limit',
      },
    );

    final response = await _client.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Ошибка Hugging Face API: HTTP ${response.statusCode}');
    }

    final list = jsonDecode(response.body) as List<dynamic>;
    return list.map((item) {
      final map = item as Map<String, dynamic>;
      return HfModelSearchResult(
        repoId: (map['id'] ?? map['modelId'] ?? '') as String,
        downloads: (map['downloads'] as int?) ?? 0,
        likes: (map['likes'] as int?) ?? 0,
        tags: ((map['tags'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
    }).toList();
  }

  /// Получает список всех `.gguf` (и `mmproj`) файлов внутри репозитория с их точным размером.
  Future<List<HfRepoFile>> getRepoGgufFiles(String repoId) async {
    final uri = Uri.parse('$_baseUrl/models/$repoId/tree/main');
    final response = await _client.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Не удалось получить файлы $repoId: HTTP ${response.statusCode}');
    }

    final entries = jsonDecode(response.body) as List<dynamic>;
    final files = <HfRepoFile>[];

    for (final entry in entries) {
      final map = entry as Map<String, dynamic>;
      if (map['type'] != 'file') continue;

      final path = (map['path'] as String?) ?? '';
      if (!path.toLowerCase().endsWith('.gguf')) continue;

      final lfs = map['lfs'] as Map<String, dynamic>?;
      final size = (lfs?['size'] as int?) ?? (map['size'] as int?) ?? 0;
      final isMmproj = path.toLowerCase().contains('mmproj');

      files.add(
        HfRepoFile(
          fileName: path,
          sizeBytes: size,
          isMmproj: isMmproj,
        ),
      );
    }

    // Сортируем: сначала основные модели по размеру, затем mmproj
    files.sort((a, b) {
      if (a.isMmproj != b.isMmproj) return a.isMmproj ? 1 : -1;
      return a.sizeBytes.compareTo(b.sizeBytes);
    });

    return files;
  }

  /// Конвертирует выбранный файл из репозитория в [LocalModel].
  LocalModel buildLocalModelFromHf({
    required String repoId,
    required HfRepoFile mainFile,
    HfRepoFile? mmprojFile,
  }) {
    final lower = mainFile.fileName.toLowerCase();
    final isUncensored = lower.contains('abliterated') ||
        lower.contains('uncensored') ||
        lower.contains('dolphin') ||
        repoId.toLowerCase().contains('abliterated') ||
        repoId.toLowerCase().contains('uncensored');

    return LocalModel(
      id: '${repoId.replaceAll('/', '_')}_${mainFile.fileName}',
      name: mainFile.fileName.replaceAll('.gguf', ''),
      repoId: repoId,
      fileName: mainFile.fileName,
      mmprojFileName: mmprojFile?.fileName,
      sizeBytes: mainFile.sizeBytes,
      mmprojSizeBytes: mmprojFile?.sizeBytes ?? 0,
      isUncensored: isUncensored,
      isVision: mmprojFile != null,
      quant: _extractQuant(mainFile.fileName),
      chatTemplate: ChatTemplateType.auto,
      description: 'Hugging Face: $repoId',
    );
  }

  String _extractQuant(String fileName) {
    final match = RegExp(
      r'(IQ[1-4]_[A-Z0-9_]+|Q[2-8]_[A-Z0-9_]+|F16|BF16)',
      caseSensitive: false,
    ).firstMatch(fileName);
    return match?.group(0)?.toUpperCase() ?? 'GGUF';
  }
}
