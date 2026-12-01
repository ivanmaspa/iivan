import 'package:iivan/data/models/local_model.dart';

class PromptMessage {
  final String role; // 'system' | 'user' | 'assistant'
  final String content;

  const PromptMessage({
    required this.role,
    required this.content,
  });
}

/// Форматирует историю диалога под выбранный или автоопределённый Chat Template.
class ChatTemplateFormatter {
  const ChatTemplateFormatter();

  String format({
    required ChatTemplateType template,
    required String systemPrompt,
    required List<PromptMessage> history,
    bool suppressThinkTokens = false,
  }) {
    final resolved =
        template == ChatTemplateType.auto ? ChatTemplateType.chatml : template;

    switch (resolved) {
      case ChatTemplateType.llama3:
        return _formatLlama3(systemPrompt, history);
      case ChatTemplateType.gemma:
        return _formatGemma(systemPrompt, history);
      case ChatTemplateType.deepseek:
        return _formatDeepSeek(systemPrompt, history, suppressThinkTokens);
      case ChatTemplateType.chatml:
      case ChatTemplateType.auto:
        return _formatChatMl(systemPrompt, history, suppressThinkTokens);
    }
  }

  List<String> stopSequences(ChatTemplateType template) {
    final resolved =
        template == ChatTemplateType.auto ? ChatTemplateType.chatml : template;
    switch (resolved) {
      case ChatTemplateType.llama3:
        return const ['<|eot_id|>', '<|end_of_text|>'];
      case ChatTemplateType.gemma:
        return const ['<end_of_turn>', '<eos>'];
      case ChatTemplateType.deepseek:
        return const ['<｜end▁of▁sentence｜>', '<|EOT|>'];
      case ChatTemplateType.chatml:
      case ChatTemplateType.auto:
        return const ['<|im_end|>', '<|endoftext|>'];
    }
  }

  String _formatChatMl(
    String systemPrompt,
    List<PromptMessage> history,
    bool suppressThink,
  ) {
    final sb = StringBuffer();
    if (systemPrompt.trim().isNotEmpty) {
      sb.writeln('<|im_start|>system\n${systemPrompt.trim()}<|im_end|>');
    }
    for (final msg in history) {
      sb.writeln('<|im_start|>${msg.role}\n${msg.content}<|im_end|>');
    }
    sb.write('<|im_start|>assistant\n');
    if (suppressThink) {
      sb.write('<think>\n</think>\n');
    }
    return sb.toString();
  }

  String _formatLlama3(String systemPrompt, List<PromptMessage> history) {
    final sb = StringBuffer();
    if (systemPrompt.trim().isNotEmpty) {
      sb.write(
        '<|start_header_id|>system<|end_header_id|>\n\n'
        '${systemPrompt.trim()}<|eot_id|>',
      );
    }
    for (final msg in history) {
      sb.write(
        '<|start_header_id|>${msg.role}<|end_header_id|>\n\n'
        '${msg.content}<|eot_id|>',
      );
    }
    sb.write('<|start_header_id|>assistant<|end_header_id|>\n\n');
    return sb.toString();
  }

  String _formatGemma(String systemPrompt, List<PromptMessage> history) {
    final sb = StringBuffer();
    var systemInjected = false;

    for (final msg in history) {
      final role = msg.role == 'assistant' ? 'model' : 'user';
      var content = msg.content;
      if (!systemInjected && role == 'user' && systemPrompt.trim().isNotEmpty) {
        content = '${systemPrompt.trim()}\n\n$content';
        systemInjected = true;
      }
      sb.writeln('<start_of_turn>$role\n$content<end_of_turn>');
    }
    sb.write('<start_of_turn>model\n');
    return sb.toString();
  }

  String _formatDeepSeek(
    String systemPrompt,
    List<PromptMessage> history,
    bool suppressThink,
  ) {
    final sb = StringBuffer();
    if (systemPrompt.trim().isNotEmpty) {
      sb.writeln(systemPrompt.trim());
    }
    for (final msg in history) {
      if (msg.role == 'user') {
        sb.write('<｜User｜>${msg.content}');
      } else if (msg.role == 'assistant') {
        sb.write('<｜Assistant｜>${msg.content}<｜end▁of▁sentence｜>');
      }
    }
    sb.write('<｜Assistant｜>');
    // Трюк для мгновенного ответа DeepSeek-R1 без долгого блока <think>
    if (suppressThink) {
      sb.write('<think>\n</think>\n');
    }
    return sb.toString();
  }
}
