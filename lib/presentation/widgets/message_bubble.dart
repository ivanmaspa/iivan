import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:iivan/data/models/chat_message.dart';
import 'package:iivan/presentation/widgets/liquid_glass.dart';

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
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        child: LiquidGlassContainer(
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
          padding: const EdgeInsets.all(13),
          borderRadius: 20,
          blurSigma: isUser ? 16 : 22,
          variant:
              isUser ? LiquidGlassVariant.frosted : LiquidGlassVariant.regular,
          tintColor: isUser ? const Color(0xFF00D2FF) : Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.attachmentName != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: LiquidGlassPill(
                    selected: true,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.description_outlined, size: 14),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            message.totalChunks != null
                                ? '${message.attachmentName} • фрагментов: ${message.usedChunksCount}/${message.totalChunks}'
                                : message.attachmentName!,
                            style: const TextStyle(fontSize: 11),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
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
                        borderRadius: BorderRadius.circular(12),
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
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                )
              else
                MarkdownBody(
                  data: message.content.isEmpty ? 'Печатает...' : message.content,
                  selectable: true,
                ),
              if (!isUser && message.content.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.tokensPerSecond != null &&
                        message.tokensPerSecond! > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: Colors.white.withOpacity(0.08),
                        ),
                        child: Text(
                          '${message.tokensPerSecond!.toStringAsFixed(1)} tok/s'
                          '${message.totalTokens != null ? ' • ${message.totalTokens} ток.' : ''}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF7CF7FF),
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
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
      ),
    );
  }
}
