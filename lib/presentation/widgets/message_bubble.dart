import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:iivan/data/models/chat_message.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isLastAssistant;
  final VoidCallback? onRegenerate;

  const MessageBubble({
    super.key,
    required this.message,
    this.isLastAssistant = false,
    this.onRegenerate,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final theme = Theme.of(context);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.attachmentName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.description_outlined, size: 16),
                  label: Text(
                    message.totalChunks != null
                        ? '${message.attachmentName} (фрагментов: ${message.usedChunksCount}/${message.totalChunks})'
                        : message.attachmentName!,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            if (message.imagePaths.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: message.imagePaths.map((path) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(path),
                        width: 110,
                        height: 110,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.broken_image, size: 48),
                      ),
                    );
                  }).toList(),
                ),
              ),
            if (isUser)
              SelectableText(
                message.content,
                style: theme.textTheme.bodyMedium,
              )
            else
              MarkdownBody(
                data: message.content.isEmpty ? '...' : message.content,
                selectable: true,
              ),
            if (!isUser && message.content.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.tokensPerSecond != null &&
                      message.tokensPerSecond! > 0)
                    Text(
                      '${message.tokensPerSecond!.toStringAsFixed(1)} токен/сек'
                      '${message.totalTokens != null ? ' • ${message.totalTokens} ток.' : ''}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  const SizedBox(width: 8),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    tooltip: 'Копировать',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: message.content));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Скопировано'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
                  ),
                  if (isLastAssistant && onRegenerate != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 16,
                      tooltip: 'Перегенерировать',
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: onRegenerate,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
