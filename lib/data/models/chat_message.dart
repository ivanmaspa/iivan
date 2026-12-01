import 'dart:convert';

class ChatSession {
  final String id;
  final String title;
  final String? modelId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ChatSession({
    required this.id,
    required this.title,
    this.modelId,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'model_id': modelId,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory ChatSession.fromMap(Map<String, dynamic> map) => ChatSession(
        id: map['id'] as String,
        title: map['title'] as String,
        modelId: map['model_id'] as String?,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );
}

class ChatMessage {
  final String id;
  final String chatId;
  final String role; // 'user' | 'assistant'
  final String content;
  final List<String> imagePaths;
  final String? attachmentName;
  final int? usedChunksCount;
  final int? totalChunks;
  final double? tokensPerSecond;
  final int? totalTokens;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.role,
    required this.content,
    this.imagePaths = const [],
    this.attachmentName,
    this.usedChunksCount,
    this.totalChunks,
    this.tokensPerSecond,
    this.totalTokens,
    required this.createdAt,
  });

  ChatMessage copyWith({
    String? content,
    double? tokensPerSecond,
    int? totalTokens,
    int? usedChunksCount,
    int? totalChunks,
  }) {
    return ChatMessage(
      id: id,
      chatId: chatId,
      role: role,
      content: content ?? this.content,
      imagePaths: imagePaths,
      attachmentName: attachmentName,
      usedChunksCount: usedChunksCount ?? this.usedChunksCount,
      totalChunks: totalChunks ?? this.totalChunks,
      tokensPerSecond: tokensPerSecond ?? this.tokensPerSecond,
      totalTokens: totalTokens ?? this.totalTokens,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'chat_id': chatId,
        'role': role,
        'content': content,
        'image_paths': jsonEncode(imagePaths),
        'attachment_name': attachmentName,
        'used_chunks_count': usedChunksCount,
        'total_chunks': totalChunks,
        'tokens_per_second': tokensPerSecond,
        'total_tokens': totalTokens,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    final rawImages = map['image_paths'] as String?;
    final images = rawImages != null && rawImages.isNotEmpty
        ? (jsonDecode(rawImages) as List<dynamic>).cast<String>()
        : const <String>[];

    return ChatMessage(
      id: map['id'] as String,
      chatId: map['chat_id'] as String,
      role: map['role'] as String,
      content: map['content'] as String,
      imagePaths: images,
      attachmentName: map['attachment_name'] as String?,
      usedChunksCount: map['used_chunks_count'] as int?,
      totalChunks: map['total_chunks'] as int?,
      tokensPerSecond: (map['tokens_per_second'] as num?)?.toDouble(),
      totalTokens: map['total_tokens'] as int?,
      createdAt:
          DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    );
  }
}
