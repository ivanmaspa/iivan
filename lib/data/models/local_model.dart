enum ChatTemplateType {
  auto,
  chatml,
  llama3,
  gemma,
  deepseek,
}

/// Описание локальной или доступной для скачивания GGUF-модели.
class LocalModel {
  final String id;
  final String name;
  final String repoId;
  final String fileName;
  final String? mmprojFileName;
  final String? localPath;
  final String? mmprojLocalPath;
  final int sizeBytes;
  final int mmprojSizeBytes;
  final bool isUncensored;
  final bool isVision;
  final String quant;
  final ChatTemplateType chatTemplate;
  final String description;

  const LocalModel({
    required this.id,
    required this.name,
    required this.repoId,
    required this.fileName,
    this.mmprojFileName,
    this.localPath,
    this.mmprojLocalPath,
    required this.sizeBytes,
    this.mmprojSizeBytes = 0,
    this.isUncensored = false,
    this.isVision = false,
    this.quant = 'Q4_K_M',
    this.chatTemplate = ChatTemplateType.auto,
    this.description = '',
  });

  int get totalSizeBytes => sizeBytes + mmprojSizeBytes;

  bool get isDownloaded => localPath != null && localPath!.isNotEmpty;

  String get downloadUrl =>
      'https://huggingface.co/$repoId/resolve/main/$fileName?download=true';

  String? get mmprojDownloadUrl => mmprojFileName == null
      ? null
      : 'https://huggingface.co/$repoId/resolve/main/$mmprojFileName?download=true';

  LocalModel copyWith({
    String? localPath,
    String? mmprojLocalPath,
    int? sizeBytes,
    int? mmprojSizeBytes,
    ChatTemplateType? chatTemplate,
  }) {
    return LocalModel(
      id: id,
      name: name,
      repoId: repoId,
      fileName: fileName,
      mmprojFileName: mmprojFileName,
      localPath: localPath ?? this.localPath,
      mmprojLocalPath: mmprojLocalPath ?? this.mmprojLocalPath,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      mmprojSizeBytes: mmprojSizeBytes ?? this.mmprojSizeBytes,
      isUncensored: isUncensored,
      isVision: isVision,
      quant: quant,
      chatTemplate: chatTemplate ?? this.chatTemplate,
      description: description,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'repo_id': repoId,
      'file_name': fileName,
      'mmproj_file_name': mmprojFileName,
      'local_path': localPath,
      'mmproj_local_path': mmprojLocalPath,
      'size_bytes': sizeBytes,
      'mmproj_size_bytes': mmprojSizeBytes,
      'is_uncensored': isUncensored ? 1 : 0,
      'is_vision': isVision ? 1 : 0,
      'quant': quant,
      'chat_template': chatTemplate.name,
      'description': description,
    };
  }

  factory LocalModel.fromMap(Map<String, dynamic> map) {
    return LocalModel(
      id: map['id'] as String,
      name: map['name'] as String,
      repoId: map['repo_id'] as String,
      fileName: map['file_name'] as String,
      mmprojFileName: map['mmproj_file_name'] as String?,
      localPath: map['local_path'] as String?,
      mmprojLocalPath: map['mmproj_local_path'] as String?,
      sizeBytes: (map['size_bytes'] as int?) ?? 0,
      mmprojSizeBytes: (map['mmproj_size_bytes'] as int?) ?? 0,
      isUncensored: (map['is_uncensored'] as int?) == 1,
      isVision: (map['is_vision'] as int?) == 1,
      quant: (map['quant'] as String?) ?? 'Q4_K_M',
      chatTemplate: ChatTemplateType.values.firstWhere(
        (e) => e.name == map['chat_template'],
        orElse: () => ChatTemplateType.auto,
      ),
      description: (map['description'] as String?) ?? '',
    );
  }
}
