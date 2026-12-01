import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:iivan/data/models/local_model.dart';

class GgufHeaderInfo {
  final int version;
  final String? architecture;
  final String? chatTemplateRaw;
  final ChatTemplateType detectedTemplate;

  const GgufHeaderInfo({
    required this.version,
    this.architecture,
    this.chatTemplateRaw,
    required this.detectedTemplate,
  });
}

/// Быстрый парсер заголовка GGUF прямо с диска (читает только метаданные без загрузки тензоров).
/// Используется для мгновенного автоопределения Chat Template.
class GgufMetadataReader {
  static const int _ggufMagic = 0x46554747; // "GGUF" in little-endian

  Future<GgufHeaderInfo> inspectFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return const GgufHeaderInfo(
        version: 0,
        detectedTemplate: ChatTemplateType.chatml,
      );
    }

    // Читаем первые 256 КБ — этого с запасом хватает для KV-метаданных GGUF
    final raf = await file.open(mode: FileMode.read);
    try {
      final length = await raf.length();
      final toRead = length < 262144 ? length : 262144;
      final bytes = await raf.read(toRead);
      return _parseHeader(bytes);
    } catch (_) {
      return _fallbackFromFileName(filePath);
    } finally {
      await raf.close();
    }
  }

  GgufHeaderInfo _parseHeader(Uint8List bytes) {
    if (bytes.length < 24) {
      return const GgufHeaderInfo(
        version: 0,
        detectedTemplate: ChatTemplateType.chatml,
      );
    }

    final data = ByteData.sublistView(bytes);
    final magic = data.getUint32(0, Endian.little);
    if (magic != _ggufMagic) {
      return const GgufHeaderInfo(
        version: 0,
        detectedTemplate: ChatTemplateType.chatml,
      );
    }

    final version = data.getUint32(4, Endian.little);
    // Для быстрого и безопасного извлечения без полного обхода сложных массивов
    // ищем известные маркеры в ASCII/UTF-8 срезе метаданных.
    final rawText = utf8.decode(bytes, allowMalformed: true);
    final lower = rawText.toLowerCase();

    ChatTemplateType template = ChatTemplateType.chatml;
    String? arch;

    if (lower.contains('llama') &&
        (lower.contains('<|start_header_id|>') || lower.contains('llama3'))) {
      template = ChatTemplateType.llama3;
      arch = 'llama';
    } else if (lower.contains('<｜begin▁of▁sentence｜>') ||
        lower.contains('deepseek')) {
      template = ChatTemplateType.deepseek;
      arch = 'deepseek';
    } else if (lower.contains('<start_of_turn>') || lower.contains('gemma')) {
      template = ChatTemplateType.gemma;
      arch = 'gemma';
    } else if (lower.contains('<|im_start|>') || lower.contains('qwen')) {
      template = ChatTemplateType.chatml;
      arch = 'qwen2';
    }

    return GgufHeaderInfo(
      version: version,
      architecture: arch,
      chatTemplateRaw: null,
      detectedTemplate: template,
    );
  }

  GgufHeaderInfo _fallbackFromFileName(String path) {
    final lower = path.toLowerCase();
    if (lower.contains('llama-3') || lower.contains('llama3') || lower.contains('dolphin3')) {
      return const GgufHeaderInfo(version: 3, detectedTemplate: ChatTemplateType.llama3);
    }
    if (lower.contains('deepseek')) {
      return const GgufHeaderInfo(version: 3, detectedTemplate: ChatTemplateType.deepseek);
    }
    if (lower.contains('gemma')) {
      return const GgufHeaderInfo(version: 3, detectedTemplate: ChatTemplateType.gemma);
    }
    return const GgufHeaderInfo(version: 3, detectedTemplate: ChatTemplateType.chatml);
  }
}
