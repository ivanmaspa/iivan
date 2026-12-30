import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:iivan/core/utils/gguf_metadata.dart';
import 'package:iivan/data/models/local_model.dart';

enum HfCatalogCategory {
  uncensored('Без цензуры'),
  fast('Быстрые 1B–3B'),
  top('Топ GGUF'),
  reasoning('Мышление R1'),
  vision('Зрение + mmproj'),
  coding('Код');

  final String label;
  const HfCatalogCategory(this.label);
}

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
  final bool isUncensored;

  const HfModelSearchResult({
    required this.repoId,
    required this.downloads,
    required this.likes,
    required this.tags,
    this.isUncensored = false,
  });
}

/// Живой клиент Hugging Face Hub API (как в PocketPal AI / ChatterUI)
/// с реальными источниками GGUF, mmproj и фильтром моделей без цензуры.
class HuggingFaceService {
  static const String _baseUrl = 'https://huggingface.co/api';
  final http.Client _client;

  HuggingFaceService({http.Client? client}) : _client = client ?? http.Client();

  /// Поиск GGUF-репозиториев на Hugging Face по произвольному запросу.
  Future<List<HfModelSearchResult>> searchGgufModels(
    String query, {
    int limit = 30,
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

    final response =
        await _client.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Ошибка Hugging Face API: HTTP ${response.statusCode}');
    }

    final list = jsonDecode(response.body) as List<dynamic>;
    return list.map((item) {
      final map = item as Map<String, dynamic>;
      final repoId = (map['id'] ?? map['modelId'] ?? '') as String;
      final lower = repoId.toLowerCase();
      final isUncensored = lower.contains('abliterated') ||
          lower.contains('uncensored') ||
          lower.contains('dolphin') ||
          lower.contains('josiefied') ||
          lower.contains('lorablated') ||
          lower.contains('huihui');

      return HfModelSearchResult(
        repoId: repoId,
        downloads: (map['downloads'] as int?) ?? 0,
        likes: (map['likes'] as int?) ?? 0,
        tags: ((map['tags'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        isUncensored: isUncensored,
      );
    }).toList();
  }

  /// Загружает реальный живой каталог моделей с Hugging Face по категории.
  Future<List<HfModelSearchResult>> fetchCategoryCatalog(
    HfCatalogCategory category,
  ) async {
    final queries = switch (category) {
      HfCatalogCategory.uncensored => [
          'abliterated',
          'uncensored',
          'dolphin',
          'josiefied',
        ],
      HfCatalogCategory.fast => ['Qwen2.5-3B', 'Llama-3.2-3B', 'Qwen2.5-1.5B'],
      HfCatalogCategory.top => ['bartowski', 'unsloth'],
      HfCatalogCategory.reasoning => ['DeepSeek-R1', 'QwQ'],
      HfCatalogCategory.vision => ['Qwen2.5-VL', 'MiniCPM-V', 'gemma-3'],
      HfCatalogCategory.coding => ['Qwen2.5-Coder', 'DeepSeek-Coder'],
    };

    final batches = await Future.wait(
      queries.map((q) => searchGgufModels(q, limit: 15)),
    );

    final seen = <String>{};
    final merged = <HfModelSearchResult>[];
    for (final list in batches) {
      for (final item in list) {
        if (seen.add(item.repoId)) {
          merged.add(item);
        }
      }
    }

    merged.sort((a, b) => b.downloads.compareTo(a.downloads));
    return merged;
  }

  /// Получает список всех `.gguf` и `mmproj` файлов в репозитории с точным размером.
  Future<List<HfRepoFile>> getRepoGgufFiles(String repoId) async {
    final uri = Uri.parse('$_baseUrl/models/$repoId/tree/main');
    final response =
        await _client.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception(
        'Не удалось получить файлы $repoId: HTTP ${response.statusCode}',
      );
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

      // В каталогах Hugging Face рядом с моделями лежат LoRA-адаптеры,
      // mmproj-проекторы и части сплитов — ИИван не может их загрузить
      // как основную модель, поэтому сразу их не предлагаем.
      if (!isMmproj && !GgufMetadataReader.isBaseModelFileName(path)) {
        continue;
      }

      files.add(
        HfRepoFile(
          fileName: path,
          sizeBytes: size,
          isMmproj: isMmproj,
        ),
      );
    }

    files.sort((a, b) {
      if (a.isMmproj != b.isMmproj) return a.isMmproj ? 1 : -1;
      return a.sizeBytes.compareTo(b.sizeBytes);
    });

    return files;
  }

  LocalModel buildLocalModelFromHf({
    required String repoId,
    required HfRepoFile mainFile,
    HfRepoFile? mmprojFile,
  }) {
    final lower = mainFile.fileName.toLowerCase();
    final repoLower = repoId.toLowerCase();
    final isUncensored = lower.contains('abliterated') ||
        lower.contains('uncensored') ||
        lower.contains('dolphin') ||
        lower.contains('josiefied') ||
        repoLower.contains('abliterated') ||
        repoLower.contains('uncensored') ||
        repoLower.contains('huihui');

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

  /// Создаёт модель из прямой ссылки на любой `.gguf` файл.
  LocalModel buildFromDirectUrl(String url) {
    final uri = Uri.parse(url.trim());
    final fileName =
        uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'model.gguf';
    final cleanName = fileName.replaceAll('.gguf', '');

    return LocalModel(
      id: 'url_${DateTime.now().millisecondsSinceEpoch}',
      name: cleanName,
      repoId: url.trim(),
      fileName: fileName,
      sizeBytes: 0,
      isUncensored: cleanName.toLowerCase().contains('abliterated') ||
          cleanName.toLowerCase().contains('uncensored'),
      quant: _extractQuant(fileName),
      chatTemplate: ChatTemplateType.auto,
      description: 'Прямая ссылка: ${uri.host}',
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
