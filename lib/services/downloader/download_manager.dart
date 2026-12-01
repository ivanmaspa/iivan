import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum DownloadStatus {
  idle,
  downloading,
  paused,
  completed,
  failed,
}

class DownloadProgress {
  final String taskId;
  final int downloadedBytes;
  final int totalBytes;
  final double speedBytesPerSec;
  final DownloadStatus status;
  final String? error;
  final String? filePath;

  const DownloadProgress({
    required this.taskId,
    required this.downloadedBytes,
    required this.totalBytes,
    this.speedBytesPerSec = 0,
    required this.status,
    this.error,
    this.filePath,
  });

  double get progress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
}

/// Менеджер загрузок крупных GGUF-файлов с поддержкой докачки через HTTP Range.
class ResumableDownloadManager {
  final Dio _dio;
  final Map<String, CancelToken> _cancelTokens = {};

  ResumableDownloadManager({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(minutes: 10),
                followRedirects: true,
                maxRedirects: 5,
              ),
            );

  Future<Directory> getModelsDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final modelsDir = Directory(p.join(appDir.path, 'models'));
    if (!await modelsDir.exists()) {
      await modelsDir.create(recursive: true);
    }
    return modelsDir;
  }

  /// Скачивает файл с поддержкой докачки (HTTP Range: bytes=<existing>-).
  Stream<DownloadProgress> downloadWithResume({
    required String taskId,
    required String url,
    required String fileName,
    int? expectedTotalBytes,
  }) async* {
    final modelsDir = await getModelsDirectory();
    final targetPath = p.join(modelsDir.path, fileName);
    final partPath = '$targetPath.part';

    final targetFile = File(targetPath);
    if (await targetFile.exists()) {
      final size = await targetFile.length();
      yield DownloadProgress(
        taskId: taskId,
        downloadedBytes: size,
        totalBytes: size,
        status: DownloadStatus.completed,
        filePath: targetPath,
      );
      return;
    }

    final partFile = File(partPath);
    var existingBytes = await partFile.exists() ? await partFile.length() : 0;

    final cancelToken = CancelToken();
    _cancelTokens[taskId] = cancelToken;

    final controller = StreamController<DownloadProgress>();

    unawaited(() async {
      IOSink? sink;
      try {
        final headers = <String, dynamic>{};
        if (existingBytes > 0) {
          headers['Range'] = 'bytes=$existingBytes-';
        }

        final response = await _dio.get<ResponseBody>(
          url,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            headers: headers,
            validateStatus: (status) =>
                status != null && (status == 200 || status == 206 || status == 416),
          ),
        );

        // Если сервер не поддержал Range (вернул 200 вместо 206), перезаписываем файл с нуля
        final isPartial = response.statusCode == 206;
        if (!isPartial && existingBytes > 0) {
          existingBytes = 0;
          if (await partFile.exists()) {
            await partFile.delete();
          }
        }

        if (response.statusCode == 416 && await partFile.exists()) {
          // Файл уже скачан полностью
          await partFile.rename(targetPath);
          final finalSize = await File(targetPath).length();
          controller.add(DownloadProgress(
            taskId: taskId,
            downloadedBytes: finalSize,
            totalBytes: finalSize,
            status: DownloadStatus.completed,
            filePath: targetPath,
          ));
          await controller.close();
          return;
        }

        final contentLengthHeader = response.headers.value(Headers.contentLengthHeader);
        final remainingLength = int.tryParse(contentLengthHeader ?? '') ?? 0;
        final totalBytes = remainingLength > 0
            ? existingBytes + remainingLength
            : (expectedTotalBytes ?? 0);

        sink = partFile.openWrite(
          mode: isPartial ? FileMode.append : FileMode.write,
        );

        var downloaded = existingBytes;
        var bytesSinceLastTick = 0;
        var lastTick = DateTime.now();

        await for (final chunk in response.data!.stream) {
          if (cancelToken.isCancelled) break;
          sink.add(chunk);
          downloaded += chunk.length;
          bytesSinceLastTick += chunk.length;

          final now = DateTime.now();
          final elapsedMs = now.difference(lastTick).inMilliseconds;
          if (elapsedMs >= 300) {
            final speed = bytesSinceLastTick / (elapsedMs / 1000.0);
            controller.add(DownloadProgress(
              taskId: taskId,
              downloadedBytes: downloaded,
              totalBytes: totalBytes,
              speedBytesPerSec: speed,
              status: DownloadStatus.downloading,
            ));
            bytesSinceLastTick = 0;
            lastTick = now;
          }
        }

        await sink.flush();
        await sink.close();
        sink = null;

        if (cancelToken.isCancelled) {
          controller.add(DownloadProgress(
            taskId: taskId,
            downloadedBytes: downloaded,
            totalBytes: totalBytes,
            status: DownloadStatus.paused,
          ));
        } else {
          await partFile.rename(targetPath);
          controller.add(DownloadProgress(
            taskId: taskId,
            downloadedBytes: downloaded,
            totalBytes: downloaded,
            status: DownloadStatus.completed,
            filePath: targetPath,
          ));
        }
      } on DioException catch (e) {
        await sink?.close();
        if (CancelToken.isCancel(e)) {
          final current = await partFile.exists() ? await partFile.length() : existingBytes;
          controller.add(DownloadProgress(
            taskId: taskId,
            downloadedBytes: current,
            totalBytes: expectedTotalBytes ?? 0,
            status: DownloadStatus.paused,
          ));
        } else {
          final current = await partFile.exists() ? await partFile.length() : existingBytes;
          controller.add(DownloadProgress(
            taskId: taskId,
            downloadedBytes: current,
            totalBytes: expectedTotalBytes ?? 0,
            status: DownloadStatus.failed,
            error: e.message ?? 'Ошибка сети при загрузке',
          ));
        }
      } catch (e) {
        await sink?.close();
        final current = await partFile.exists() ? await partFile.length() : existingBytes;
        controller.add(DownloadProgress(
          taskId: taskId,
          downloadedBytes: current,
          totalBytes: expectedTotalBytes ?? 0,
          status: DownloadStatus.failed,
          error: e.toString(),
        ));
      } finally {
        _cancelTokens.remove(taskId);
        if (!controller.isClosed) {
          await controller.close();
        }
      }
    }());

    yield* controller.stream;
  }

  /// Ставит загрузку на паузу (временный `.part` файл сохраняется для докачки).
  void pauseDownload(String taskId) {
    _cancelTokens[taskId]?.cancel('paused_by_user');
  }

  /// Удаляет временный или готовый файл модели.
  Future<void> deleteModelFile(String fileName) async {
    final modelsDir = await getModelsDirectory();
    final target = File(p.join(modelsDir.path, fileName));
    final part = File('${target.path}.part');
    if (await target.exists()) await target.delete();
    if (await part.exists()) await part.delete();
  }
}
