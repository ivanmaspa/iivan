import 'package:iivan/data/models/document_chunk.dart';

/// Разбивает длинный текст на смысловые чанки с перекрытием (overlap),
/// сохраняя границы абзацев, предложений и строк кода.
class TextChunker {
  /// Максимальный размер чанка в символах (~380–450 токенов).
  final int chunkSizeChars;

  /// Перекрытие между соседними чанками в символах.
  final int overlapChars;

  const TextChunker({
    this.chunkSizeChars = 1300,
    this.overlapChars = 220,
  });

  List<DocumentChunk> chunk({
    required String documentName,
    required String text,
  }) {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return const [];

    if (cleaned.length <= chunkSizeChars) {
      return [
        DocumentChunk(
          id: '${documentName}_0',
          documentName: documentName,
          chunkIndex: 0,
          totalChunks: 1,
          content: cleaned,
          estimatedTokens: DocumentChunk.estimateTokens(cleaned),
        ),
      ];
    }

    final rawChunks = <String>[];
    var start = 0;

    while (start < cleaned.length) {
      var end = start + chunkSizeChars;
      if (end >= cleaned.length) {
        rawChunks.add(cleaned.substring(start).trim());
        break;
      }

      // Ищем ближайшую естественную границу (абзац -> перенос строки -> конец предложения -> пробел)
      final splitPoint = _findBestSplitPoint(cleaned, start, end);
      final piece = cleaned.substring(start, splitPoint).trim();
      if (piece.isNotEmpty) {
        rawChunks.add(piece);
      }

      final nextStart = splitPoint - overlapChars;
      start = nextStart > start ? nextStart : splitPoint;
    }

    final total = rawChunks.length;
    return List<DocumentChunk>.generate(total, (index) {
      final content = rawChunks[index];
      return DocumentChunk(
        id: '${documentName}_$index',
        documentName: documentName,
        chunkIndex: index,
        totalChunks: total,
        content: content,
        estimatedTokens: DocumentChunk.estimateTokens(content),
      );
    });
  }

  int _findBestSplitPoint(String text, int start, int maxEnd) {
    final minSplit = start + (chunkSizeChars * 0.55).floor();

    // 1. Двойной перенос строки (граница абзаца)
    final doubleNewline = text.lastIndexOf('\n\n', maxEnd);
    if (doubleNewline >= minSplit) return doubleNewline + 2;

    // 2. Одинарный перенос строки (важно для исходного кода и списков)
    final singleNewline = text.lastIndexOf('\n', maxEnd);
    if (singleNewline >= minSplit) return singleNewline + 1;

    // 3. Конец предложения
    for (var i = maxEnd; i >= minSplit; i--) {
      final ch = text[i - 1];
      if ((ch == '.' || ch == '!' || ch == '?') &&
          i < text.length &&
          (text[i] == ' ' || text[i] == '\n')) {
        return i;
      }
    }

    // 4. Пробел
    final space = text.lastIndexOf(' ', maxEnd);
    if (space >= minSplit) return space + 1;

    return maxEnd;
  }
}
