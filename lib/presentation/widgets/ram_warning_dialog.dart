import 'package:flutter/material.dart';
import 'package:iivan/core/utils/memory_guard.dart';

/// Диалог предупреждения перед загрузкой модели при риске OOM / Jetsam.
Future<bool> showRamWarningDialog(
  BuildContext context,
  MemoryCheckResult check,
) async {
  if (check.isSafe || check.warningMessage == null) return true;

  final proceed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 36),
      title: const Text('Риск нехватки памяти (RAM)'),
      content: Text(check.warningMessage!),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.orange),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Всё равно загрузить'),
        ),
      ],
    ),
  );

  return proceed ?? false;
}
