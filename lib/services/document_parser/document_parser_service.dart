import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

/// Полностью офлайн-парсер документов (.pdf, .docx, .txt и файлы исходного кода).
class DocumentParserService {
  static const Set<String> _plainTextExtensions = {
    '.txt',
    '.md',
    '.markdown',
    '.csv',
    '.tsv',
    '.json',
    '.yaml',
    '.yml',
    '.xml',
    '.html',
    '.htm',
    '.css',
    '.scss',
    '.dart',
    '.py',
    '.js',
    '.jsx',
    '.ts',
    '.tsx',
    '.kt',
    '.kts',
    '.java',
    '.swift',
    '.c',
    '.cpp',
    '.cc',
    '.h',
    '.hpp',
    '.rs',
    '.go',
    '.rb',
    '.php',
    '.sql',
    '.sh',
    '.bash',
    '.ps1',
    '.env',
    '.ini',
    '.toml',
    '.log',
  };

  /// Проверяет, поддерживается ли расширение файла.
  bool isSupported(String filePath) {
    final ext = p.extension(filePath).toLowerCase();
    return ext == '.pdf' || ext == '.docx' || _plainTextExtensions.contains(ext);
  }

  /// Извлекает текст из файла по пути.
  Future<String> extractTextFromFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException('Файл не найден', filePath);
    }
    final bytes = await file.readAsBytes();
    final ext = p.extension(filePath).toLowerCase();
    return extractTextFromBytes(bytes, ext);
  }

  /// Извлекает текст из байтов с учётом расширения файла.
  String extractTextFromBytes(Uint8List bytes, String extension) {
    final ext = extension.toLowerCase();
    if (ext == '.pdf') {
      return _extractPdf(bytes);
    }
    if (ext == '.docx') {
      return _extractDocx(bytes);
    }
    return _extractPlainText(bytes);
  }

  String _extractPdf(Uint8List bytes) {
    final document = PdfDocument(inputBytes: bytes);
    try {
      final extractor = PdfTextExtractor(document);
      final buffer = StringBuffer();
      for (var i = 0; i < document.pages.count; i++) {
        final pageText = extractor.extractText(startPageIndex: i, endPageIndex: i);
        if (pageText.trim().isNotEmpty) {
          if (buffer.isNotEmpty) buffer.writeln('\n');
          buffer.write(pageText.trim());
        }
      }
      return _normalizeWhitespace(buffer.toString());
    } finally {
      document.dispose();
    }
  }

  String _extractDocx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? documentXmlFile;
    for (final file in archive) {
      if (file.name == 'word/document.xml') {
        documentXmlFile = file;
        break;
      }
    }

    if (documentXmlFile == null) {
      throw const FormatException('Некорректный .docx: отсутствует word/document.xml');
    }

    final xmlBytes = documentXmlFile.content as List<int>;
    final xmlString = utf8.decode(xmlBytes, allowMalformed: true);
    final xmlDoc = XmlDocument.parse(xmlString);

    final buffer = StringBuffer();
    // Обходим параграфы w:p, чтобы сохранить абзацную структуру
    final paragraphs = xmlDoc.findAllElements('w:p');
    for (final paragraph in paragraphs) {
      final pBuffer = StringBuffer();
      for (final node in paragraph.descendants) {
        if (node is XmlElement) {
          if (node.name.qualified == 'w:t') {
            pBuffer.write(node.innerText);
          } else if (node.name.qualified == 'w:tab') {
            pBuffer.write('\t');
          } else if (node.name.qualified == 'w:br') {
            pBuffer.write('\n');
          }
        }
      }
      final line = pBuffer.toString().trimRight();
      if (line.isNotEmpty) {
        buffer.writeln(line);
      }
    }

    return _normalizeWhitespace(buffer.toString());
  }

  String _extractPlainText(Uint8List bytes) {
    try {
      return _normalizeWhitespace(utf8.decode(bytes));
    } catch (_) {
      return _normalizeWhitespace(utf8.decode(bytes, allowMalformed: true));
    }
  }

  String _normalizeWhitespace(String text) {
    return text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}
