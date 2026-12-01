/// Фрагмент (чанк) распарсенного документа для локального BM25-поиска.
class DocumentChunk {
  final String id;
  final String documentName;
  final int chunkIndex;
  final int totalChunks;
  final String content;
  final int estimatedTokens;

  const DocumentChunk({
    required this.id,
    required this.documentName,
    required this.chunkIndex,
    required this.totalChunks,
    required this.content,
    required this.estimatedTokens,
  });

  /// Приблизительная оценка числа токенов (для смешанного RU/EN/кода ~3.2 символа на токен).
  static int estimateTokens(String text) {
    if (text.isEmpty) return 0;
    return (text.length / 3.2).ceil();
  }
}

/// Результат извлечения текста и подбора релевантных фрагментов под запрос.
class RetrievedDocumentContext {
  final String documentName;
  final int totalChunks;
  final int usedChunksCount;
  final List<DocumentChunk> selectedChunks;
  final String formattedContext;

  const RetrievedDocumentContext({
    required this.documentName,
    required this.totalChunks,
    required this.usedChunksCount,
    required this.selectedChunks,
    required this.formattedContext,
  });
}
