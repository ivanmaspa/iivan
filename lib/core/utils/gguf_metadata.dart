import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:iivan/data/models/local_model.dart';

class GgufHeaderInfo {
  final int version;
  final String? architecture;
  final String? modelType;
  final String? adapterType;
  final String? chatTemplateRaw;
  final int tensorCount;
  final ChatTemplateType detectedTemplate;

  /// Причина, по которой файл нельзя загрузить как основную модель.
  /// null означает, что файл подходит.
  final String? validationError;

  const GgufHeaderInfo({
    required this.version,
    this.architecture,
    this.modelType,
    this.adapterType,
    this.chatTemplateRaw,
    this.tensorCount = 0,
    required this.detectedTemplate,
    this.validationError,
  });

  bool get isLoadableModel => validationError == null;
}

/// Быстрый парсер заголовка GGUF прямо с диска (читает только метаданные без загрузки тензоров).
/// Используется для автоопределения Chat Template и проверки, что файл действительно
/// является поддерживаемой полной моделью, а не LoRA-адаптером, mmproj или частью сплита.
class GgufMetadataReader {
  static const int _ggufMagic = 0x46554747; // "GGUF" in little-endian
  static const int _maxHeaderBytes = 262144;

  /// Архитектуры из llama.cpp b8595b16, на котором собраны нативные библиотеки Android.
  /// Список соответствует MODEL_ARCH_NAMES в gguf-py/gguf/constants.py этой ревизии.
  static const Set<String> supportedArchitectures = {
    'llama', 'llama4', 'deci', 'falcon', 'baichuan', 'grok', 'gpt2', 'gptj',
    'gptneox', 'mpt', 'starcoder', 'refact', 'bert', 'nomic-bert',
    'nomic-bert-moe', 'neo-bert', 'jina-bert-v2', 'jina-bert-v3', 'bloom',
    'stablelm', 'qwen', 'qwen2', 'qwen2moe', 'qwen2vl', 'qwen3', 'qwen3moe',
    'qwen3vl', 'qwen3vlmoe', 'phi2', 'phi3', 'phimoe', 'plamo', 'plamo2',
    'codeshell', 'orion', 'internlm2', 'minicpm', 'minicpm3', 'gemma',
    'gemma2', 'gemma3', 'gemma3n', 'gemma-embedding', 'starcoder2', 'rwkv6',
    'rwkv6qwen2', 'rwkv7', 'arwkv7', 'mamba', 'mamba2', 'jamba', 'xverse',
    'command-r', 'cohere2', 'dbrx', 'olmo', 'olmo2', 'olmoe', 'openelm',
    'arctic', 'deepseek', 'deepseek2', 'chatglm', 'glm4', 'glm4moe', 'bitnet',
    't5', 't5encoder', 'jais', 'nemotron', 'nemotron_h', 'exaone', 'exaone4',
    'granite', 'granitemoe', 'granitehybrid', 'chameleon', 'wavtokenizer-dec',
    'plm', 'bailingmoe', 'bailingmoe2', 'dots1', 'arcee', 'ernie4_5',
    'ernie4_5-moe', 'falcon-h1', 'hunyuan-moe', 'hunyuan-dense', 'smollm3',
    'gpt-oss', 'lfm2', 'lfm2moe', 'dream', 'smallthinker', 'llada',
    'llada-moe', 'seed_oss', 'grovemoe', 'apertus', 'minimax-m2', 'cogvlm',
    'pangu-embedded',
  };

  static final RegExp _loraFileName = RegExp(
    r'(^|[-_.])lora([-_.]|$)',
    caseSensitive: false,
  );
  static final RegExp _shardFileName = RegExp(
    r'-\d{5}-of-\d{5}\.gguf$',
    caseSensitive: false,
  );

  /// Быстрая проверка имени файла из каталога Hugging Face до скачивания.
  static bool isBaseModelFileName(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.contains('mmproj')) return false;
    if (lower.contains('adapter') || lower.contains('alora')) return false;
    if (_loraFileName.hasMatch(fileName)) return false;
    if (_shardFileName.hasMatch(fileName)) return false;
    return true;
  }

  Future<GgufHeaderInfo> inspectFile(
    String filePath, {
    String? fileName,
  }) async {
    final name = fileName ?? filePath.split(Platform.pathSeparator).last;
    final file = File(filePath);
    if (!await file.exists()) {
      return GgufHeaderInfo(
        version: 0,
        detectedTemplate: ChatTemplateType.chatml,
        validationError: 'Файл модели не найден: $filePath',
      );
    }

    try {
      final raf = await file.open(mode: FileMode.read);
      try {
        final length = await raf.length();
        final toRead = length < _maxHeaderBytes ? length : _maxHeaderBytes;
        final bytes = await raf.read(toRead);
        return _parseHeader(bytes, name);
      } finally {
        await raf.close();
      }
    } catch (e) {
      return GgufHeaderInfo(
        version: 0,
        detectedTemplate: ChatTemplateType.chatml,
        validationError: 'Не удалось прочитать заголовок GGUF: $e',
      );
    }
  }

  GgufHeaderInfo _parseHeader(Uint8List bytes, String fileName) {
    if (bytes.length < 16) {
      return GgufHeaderInfo(
        version: 0,
        detectedTemplate: ChatTemplateType.chatml,
        validationError: 'Файл слишком мал и не содержит заголовок GGUF.',
      );
    }

    final data = ByteData.sublistView(bytes);
    if (data.getUint32(0, Endian.little) != _ggufMagic) {
      return GgufHeaderInfo(
        version: 0,
        detectedTemplate: ChatTemplateType.chatml,
        validationError: 'Файл не является GGUF-моделью.',
      );
    }

    final version = data.getUint32(4, Endian.little);
    if (version < 2) {
      return GgufHeaderInfo(
        version: version,
        detectedTemplate: ChatTemplateType.chatml,
        validationError: 'Версия GGUF $version не поддерживается (нужна 2 или 3).',
      );
    }

    if (bytes.length < 24) {
      return GgufHeaderInfo(
        version: version,
        detectedTemplate: ChatTemplateType.chatml,
        validationError: 'Заголовок GGUF обрезан.',
      );
    }
    final tensorCount = data.getUint64(8, Endian.little);
    final kvCount = data.getUint64(16, Endian.little);
    final reader = _GgufValueReader(data, 24);
    String? architecture;
    String? modelType;
    String? adapterType;
    String? chatTemplateRaw;

    for (var i = 0; i < kvCount; i++) {
      final key = reader.readString();
      if (key == null || !reader.hasMore) break;
      final valueType = reader.readUint32();
      if (valueType == null) break;
      final value = reader.readValue(valueType);
      if (value == null) break;

      if (value is String) {
        switch (key) {
          case 'general.architecture':
            architecture = value;
            break;
          case 'general.type':
            modelType = value;
            break;
          case 'adapter.type':
            adapterType = value;
            break;
          case 'tokenizer.chat_template':
            chatTemplateRaw = value;
            break;
        }
      }
    }

    final validationError = _validate(
      version: version,
      architecture: architecture,
      modelType: modelType,
      adapterType: adapterType,
      fileName: fileName,
    );

    return GgufHeaderInfo(
      version: version,
      architecture: architecture,
      modelType: modelType,
      adapterType: adapterType,
      chatTemplateRaw: chatTemplateRaw,
      tensorCount: tensorCount,
      detectedTemplate: _detectTemplate(chatTemplateRaw, bytes),
      validationError: validationError,
    );
  }

  String? _validate({
    required int version,
    required String? architecture,
    required String? modelType,
    required String? adapterType,
    required String fileName,
  }) {
    final type = modelType?.toLowerCase();
    if (type == 'adapter' || adapterType != null) {
      return 'Это LoRA-адаптер (${adapterType ?? type}), а не полная модель. '
          'ИИван загружает только базовые модели; адаптер нужно сначала '
          'объединить с базовой моделью.';
    }
    if (type != null && type != 'model') {
      if (architecture == 'clip' || type.contains('mmproj')) {
        return 'Это проектор зрения (mmproj), а не языковая модель.';
      }
      return 'Это не языковая модель (general.type = $modelType).';
    }
    if (architecture == 'clip') {
      return 'Это проектор зрения (mmproj), а не языковая модель.';
    }
    if (architecture == null || architecture.isEmpty) {
      return 'В GGUF нет поля general.architecture — неподдерживаемый файл.';
    }
    if (!supportedArchitectures.contains(architecture)) {
      return 'Архитектура «$architecture» не поддерживается встроенной версией '
          'llama.cpp (b8595b16). Выберите модель на архитектуре Qwen 2.5/3, '
          'Llama 3.x, Gemma, DeepSeek или другой поддерживаемой.';
    }
    if (_shardFileName.hasMatch(fileName)) {
      return 'Файл — одна из частей разрезанной модели (-of-). '
          'ИИван умеет загружать только целый single-file GGUF.';
    }
    return null;
  }

  ChatTemplateType _detectTemplate(String? template, Uint8List bytes) {
    if (template != null && template.isNotEmpty) {
      final t = template.toLowerCase();
      if (t.contains('<|start_header_id|>') || t.contains('llama3')) {
        return ChatTemplateType.llama3;
      }
      if (t.contains('<｜begin▁of▁sentence｜>') || t.contains('deepseek')) {
        return ChatTemplateType.deepseek;
      }
      if (t.contains('<start_of_turn>') || t.contains('gemma')) {
        return ChatTemplateType.gemma;
      }
      return ChatTemplateType.chatml;
    }

    final lower = utf8.decode(bytes, allowMalformed: true).toLowerCase();
    if (lower.contains('llama') &&
        (lower.contains('<|start_header_id|>') || lower.contains('llama3'))) {
      return ChatTemplateType.llama3;
    } else if (lower.contains('<｜begin▁of▁sentence｜>') ||
        lower.contains('deepseek')) {
      return ChatTemplateType.deepseek;
    } else if (lower.contains('<start_of_turn>') || lower.contains('gemma')) {
      return ChatTemplateType.gemma;
    }
    return ChatTemplateType.chatml;
  }

}

/// Безопасный читатель значений GGUF с ограничением по размеру буфера.
class _GgufValueReader {
  final ByteData _data;
  int _pos;

  _GgufValueReader(this._data, this._pos);

  int get length => _data.lengthInBytes;
  bool get hasMore => _pos < length;

  int? readUint32() {
    if (_pos + 4 > length) return null;
    final v = _data.getUint32(_pos, Endian.little);
    _pos += 4;
    return v;
  }

  String? readString() {
    if (_pos + 8 > length) return null;
    final len = _data.getUint64(_pos, Endian.little);
    _pos += 8;
    if (len > length - _pos) return null;
    final start = _pos;
    _pos += len;
    return utf8.decode(
      _data.buffer.asUint8List(_data.offsetInBytes + start, len),
      allowMalformed: true,
    );
  }

  Object? readValue(int type, {int depth = 0}) {
    if (depth > 2) return null;
    const sizes = {
      0: 1, 1: 2, 2: 4, 3: 4, 4: 8, 5: 8, 6: 4, 7: 8, 10: 8, 11: 4,
    };
    final size = sizes[type];
    if (size != null) {
      if (_pos + size > length) return null;
      final raw = _data.getUint8(_pos);
      _pos += size;
      // Числовые значения нас не интересуют, но возвращаем не-null,
      // чтобы продолжить обход KV-заголовка.
      return raw;
    }
    if (type == 8) return readString();
    if (type == 9) {
      if (_pos + 12 > length) return null;
      final count = _data.getUint64(_pos, Endian.little);
      _pos += 8;
      final elemType = _data.getUint32(_pos, Endian.little);
      _pos += 4;
      if (count > 4096) {
        _pos = length;
        return null;
      }
      final items = <Object?>[];
      for (var i = 0; i < count; i++) {
        final v = readValue(elemType, depth: depth + 1);
        if (v == null) return null;
        items.add(v);
      }
      return items;
    }
    return null;
  }
}
