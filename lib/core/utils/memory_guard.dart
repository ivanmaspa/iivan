import 'dart:io';

import 'package:flutter/services.dart';
import 'package:iivan/core/constants/app_constants.dart';

class DeviceMemoryInfo {
  final int totalRamBytes;
  final int availableRamBytes;
  final bool lowMemory;

  const DeviceMemoryInfo({
    required this.totalRamBytes,
    required this.availableRamBytes,
    this.lowMemory = false,
  });

  double get totalRamGb => totalRamBytes / (1024 * 1024 * 1024);
  double get availableRamGb => availableRamBytes / (1024 * 1024 * 1024);
}

class MemoryCheckResult {
  final bool isSafe;
  final int modelTotalBytes;
  final int safeThresholdBytes;
  final DeviceMemoryInfo memoryInfo;
  final String? warningMessage;

  const MemoryCheckResult({
    required this.isSafe,
    required this.modelTotalBytes,
    required this.safeThresholdBytes,
    required this.memoryInfo,
    this.warningMessage,
  });
}

/// Защита от вылетов по памяти (OOM на Android и Jetsam на iOS).
class MemoryGuard {
  static const MethodChannel _channel = MethodChannel(AppConstants.memoryChannel);

  /// Получает реальную информацию о RAM устройства через нативный MethodChannel.
  Future<DeviceMemoryInfo> getDeviceMemoryInfo() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('getMemoryInfo');
      if (map != null) {
        return DeviceMemoryInfo(
          totalRamBytes: (map['totalRamBytes'] as num?)?.toInt() ?? 0,
          availableRamBytes: (map['availableRamBytes'] as num?)?.toInt() ?? 0,
          lowMemory: (map['lowMemory'] as bool?) ?? false,
        );
      }
    } catch (_) {
      // Fallback для десктопных/тестовых окружений без нативного канала
    }
    return const DeviceMemoryInfo(
      totalRamBytes: 8 * 1024 * 1024 * 1024,
      availableRamBytes: 4 * 1024 * 1024 * 1024,
      lowMemory: false,
    );
  }

  /// Проверяет, безопасно ли загружать модель (.gguf + mmproj) в память при текущем n_ctx.
  Future<MemoryCheckResult> checkBeforeModelLoad({
    required String modelPath,
    String? mmprojPath,
    required int nCtx,
  }) async {
    final mem = await getDeviceMemoryInfo();
    final ggufSize = await _safeFileSize(modelPath);
    final mmprojSize = mmprojPath != null ? await _safeFileSize(mmprojPath) : 0;

    // Грубая оценка KV-кэша (в байтах) пропорционально n_ctx (~128 КБ на токен для 3B–8B)
    final kvCacheEstimateBytes = nCtx * 96 * 1024;
    final totalWeightsBytes = ggufSize + mmprojSize;
    final estimatedFootprint = totalWeightsBytes + kvCacheEstimateBytes;

    final safeRatio = AppConstants.safeRamRatio;
    final safeThresholdBytes = (mem.totalRamBytes * safeRatio).floor();

    final exceedsThreshold =
        mem.totalRamBytes > 0 && totalWeightsBytes > safeThresholdBytes;
    final exceedsAvailable =
        mem.availableRamBytes > 0 && estimatedFootprint > mem.availableRamBytes;

    String? warning;
    if (exceedsThreshold || exceedsAvailable || mem.lowMemory) {
      final totalGb = (totalWeightsBytes / (1024 * 1024 * 1024)).toStringAsFixed(2);
      final safeGb = (safeThresholdBytes / (1024 * 1024 * 1024)).toStringAsFixed(2);
      final availGb = mem.availableRamGb.toStringAsFixed(2);
      final pct = (safeRatio * 100).round();
      final osName = Platform.isIOS ? 'iOS (Jetsam)' : 'Android';

      warning =
          'Вес файлов модели ($totalGb ГБ) превышает безопасный порог $pct% от RAM $osName ($safeGb ГБ). '
          'Свободно сейчас: $availGb ГБ.\n\n'
          'Возможен аварийный вылет приложения. Рекомендуется выбрать модель меньшего размера, '
          'уменьшить n_ctx или убедиться, что включён use_mmap.';
    }

    return MemoryCheckResult(
      isSafe: warning == null,
      modelTotalBytes: totalWeightsBytes,
      safeThresholdBytes: safeThresholdBytes,
      memoryInfo: mem,
      warningMessage: warning,
    );
  }

  Future<int> _safeFileSize(String path) async {
    if (path.isEmpty) return 0;
    final file = File(path);
    if (!await file.exists()) return 0;
    return file.length();
  }
}
