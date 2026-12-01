import 'dart:math' as math;

import 'package:iivan/data/models/document_chunk.dart';

/// Локальный ранжировщик чанков на базе Okapi BM25.
/// Позволяет извлекать самые релевантные фрагменты документа под запрос пользователя,
/// не переполняя окно контекста (n_ctx) локальной модели.
class Bm25Retriever {
  final double k1;
  final double b;

  const Bm25Retriever({
    this.k1 = 1.5,
    this.b = 0.75,
  });

  static final RegExp _tokenRegex = RegExp(
    r'[a-zA-Zа-яА-ЯёЁ0-9_]+',
    unicode: true,
  );

  static const Set<String> _stopWords = {
    // RU
    'и', 'в', 'во', 'не', 'что', 'он', 'на', 'я', 'с', 'со', 'как', 'а', 'то',
    'все', 'она', 'так', 'его', 'но', 'да', 'ты', 'к', 'у', 'же', 'вы', 'за',
    'бы', 'по', 'только', 'ее', 'мне', 'было', 'вот', 'от', 'меня', 'еще',
    'нет', 'о', 'из', 'ему', 'теперь', 'когда', 'даже', 'ну', 'вдруг', 'ли',
    'если', 'уже', 'или', 'ни', 'быть', 'был', 'него', 'до', 'вас', 'нибудь',
    'опять', 'уж', 'вам', 'ведь', 'там', 'потом', 'себя', 'ничего', 'ей',
    'может', 'они', 'тут', 'где', 'есть', 'надо', 'ней', 'для', 'мы', 'тебя',
    'их', 'чем', 'была', 'сам', 'чтоб', 'без', 'будто', 'чего', 'раз', 'тоже',
    'себе', 'под', 'будет', 'ж', 'тогда', 'кто', 'этот', 'того', 'потому',
    'этого', 'какой', 'совсем', 'ним', 'здесь', 'этом', 'один', 'почти', 'мой',
    'тем', 'чтобы', 'нее', 'сейчас', 'были', 'куда', 'зачем', 'всех', 'никогда',
    'можно', 'при', 'наконец', 'два', 'об', 'другой', 'хоть', 'после', 'над',
    'больше', 'тот', 'через', 'эти', 'нас', 'про', 'всего', 'них', 'какая',
    'много', 'разве', 'три', 'эту', 'моя', 'впрочем', 'хорошо', 'свою', 'этой',
    'перед', 'иногда', 'лучше', 'чуть', 'том', 'нельзя', 'такой', 'им', 'более',
    'всегда', 'конечно', 'всю', 'между',
    // EN
    'the', 'a', 'an', 'and', 'or', 'but', 'in', 'on', 'at', 'to', 'for', 'of',
    'with', 'by', 'from', 'is', 'are', 'was', 'were', 'be', 'been', 'being',
    'have', 'has', 'had', 'do', 'does', 'did', 'will', 'would', 'could',
    'should', 'may', 'might', 'this', 'that', 'these', 'those', 'it', 'its',
    'as', 'if', 'not', 'no', 'can', 'what', 'which', 'who', 'how', 'when',
    'where', 'why',
  };

  /// Токенизация текста с лёгким стеммингом (усечением длинных окончаний) для RU/EN.
  List<String> tokenize(String text) {
    final matches = _tokenRegex.allMatches(text.toLowerCase());
    final tokens = <String>[];
    for (final m in matches) {
      var token = m.group(0)!;
      if (token.length < 2 || _stopWords.contains(token)) continue;
      if (token.length > 5) {
        // Грубая нормализация окончаний для лучшего совпадения словоформ без словарей
        token = token.substring(0, token.length - 1);
      }
      tokens.add(token);
    }
    return tokens;
  }

  /// Выбирает наиболее релевантные чанки под [query], не превышая [maxContextTokens].
  RetrievedDocumentContext retrieve({
    required String documentName,
    required List<DocumentChunk> chunks,
    required String query,
    required int maxContextTokens,
  }) {
    if (chunks.isEmpty) {
      return RetrievedDocumentContext(
        documentName: documentName,
        totalChunks: 0,
        usedChunksCount: 0,
        selectedChunks: const [],
        formattedContext: '',
      );
    }

    // Если весь документ целиком помещается в доступный бюджет токенов — отдаём всё по порядку
    final totalDocTokens = chunks.fold<int>(0, (sum, c) => sum + c.estimatedTokens);
    if (totalDocTokens <= maxContextTokens) {
      return RetrievedDocumentContext(
        documentName: documentName,
        totalChunks: chunks.length,
        usedChunksCount: chunks.length,
        selectedChunks: chunks,
        formattedContext: _formatChunks(documentName, chunks),
      );
    }

    final queryTokens = tokenize(query);
    if (queryTokens.isEmpty) {
      // Если запрос состоит из стоп-слов/пунктуации — берём первые чанки в пределах бюджета
      final fallback = _takeWithinBudget(chunks, maxContextTokens);
      return RetrievedDocumentContext(
        documentName: documentName,
        totalChunks: chunks.length,
        usedChunksCount: fallback.length,
        selectedChunks: fallback,
        formattedContext: _formatChunks(documentName, fallback),
      );
    }

    // Подготовка TF и DF для BM25
    final docTokensList = <List<String>>[];
    final docFreq = <String, int>{};
    var totalLen = 0;

    for (final chunk in chunks) {
      final tokens = tokenize(chunk.content);
      docTokensList.add(tokens);
      totalLen += tokens.length;

      final unique = tokens.toSet();
      for (final term in unique) {
        docFreq[term] = (docFreq[term] ?? 0) + 1;
      }
    }

    final n = chunks.length;
    final avgDocLen = totalLen / math.max(1, n);

    final scored = <_ScoredChunk>[];
    for (var i = 0; i < n; i++) {
      final tokens = docTokensList[i];
      final docLen = tokens.length;
      if (docLen == 0) {
        scored.add(_ScoredChunk(chunks[i], 0.0));
        continue;
      }

      final tfMap = <String, int>{};
      for (final t in tokens) {
        tfMap[t] = (tfMap[t] ?? 0) + 1;
      }

      var score = 0.0;
      for (final qTerm in queryTokens) {
        final df = docFreq[qTerm] ?? 0;
        if (df == 0) continue;

        final tf = tfMap[qTerm] ?? 0;
        if (tf == 0) continue;

        final idf = math.log(((n - df + 0.5) / (df + 0.5)) + 1.0);
        final numerator = tf * (k1 + 1.0);
        final denominator = tf + k1 * (1.0 - b + b * (docLen / avgDocLen));
        score += idf * (numerator / denominator);
      }

      scored.add(_ScoredChunk(chunks[i], score));
    }

    // Сортируем по убыванию релевантности BM25
    scored.sort((a, b) => b.score.compareTo(a.score));

    final selected = <DocumentChunk>[];
    var usedTokens = 0;

    for (final item in scored) {
      if (selected.isNotEmpty && item.score <= 0) break;
      if (usedTokens + item.chunk.estimatedTokens > maxContextTokens) {
        if (selected.isEmpty) {
          // Гарантируем хотя бы 1 чанк, чтобы модель получила контекст
          selected.add(item.chunk);
        }
        break;
      }
      selected.add(item.chunk);
      usedTokens += item.chunk.estimatedTokens;
    }

    // Восстанавливаем исходный порядок фрагментов в документе для связного чтения моделью
    selected.sort((a, b) => a.chunkIndex.compareTo(b.chunkIndex));

    return RetrievedDocumentContext(
      documentName: documentName,
      totalChunks: chunks.length,
      usedChunksCount: selected.length,
      selectedChunks: selected,
      formattedContext: _formatChunks(documentName, selected),
    );
  }

  List<DocumentChunk> _takeWithinBudget(List<DocumentChunk> chunks, int budget) {
    final result = <DocumentChunk>[];
    var used = 0;
    for (final c in chunks) {
      if (used + c.estimatedTokens > budget && result.isNotEmpty) break;
      result.add(c);
      used += c.estimatedTokens;
    }
    return result;
  }

  String _formatChunks(String documentName, List<DocumentChunk> chunks) {
    final buffer = StringBuffer();
    buffer.writeln('=== Документ: $documentName (фрагментов: ${chunks.length}) ===');
    for (final chunk in chunks) {
      buffer.writeln('[Фрагмент ${chunk.chunkIndex + 1}/${chunk.totalChunks}]');
      buffer.writeln(chunk.content);
      buffer.writeln();
    }
    buffer.writeln('=== Конец контекста документа ===');
    return buffer.toString().trim();
  }
}

class _ScoredChunk {
  final DocumentChunk chunk;
  final double score;

  const _ScoredChunk(this.chunk, this.score);
}
