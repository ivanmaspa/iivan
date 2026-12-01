import 'dart:io';
import 'dart:math' as math;

class AppConstants {
  AppConstants._();

  static const String appName = 'ИИван';
  static const String memoryChannel = 'com.iivan.app/memory';

  // Безопасные пороги памяти (55% на iOS из-за Jetsam, 65% на Android)
  static const double iosSafeRamRatio = 0.55;
  static const double androidSafeRamRatio = 0.65;

  static double get safeRamRatio =>
      Platform.isIOS ? iosSafeRamRatio : androidSafeRamRatio;

  // Лимиты контекста (n_ctx)
  static const int minContextSize = 1024;
  static const int maxContextSize = 8192;
  static const int defaultContextSize = 4096;

  // Оптимальное число потоков (избегаем перегрузки энергоэффективных ядер)
  static int get defaultThreads =>
      math.max(2, math.min(6, Platform.numberOfProcessors - 2));
}
