import 'package:iivan/data/models/chat_message.dart';
import 'package:iivan/data/models/local_model.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Локальная SQLite-база для истории чатов, сообщений и списка загруженных моделей.
class ChatDatabase {
  ChatDatabase._();
  static final ChatDatabase instance = ChatDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'iivan_local.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE chats (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            model_id TEXT,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE messages (
            id TEXT PRIMARY KEY,
            chat_id TEXT NOT NULL,
            role TEXT NOT NULL,
            content TEXT NOT NULL,
            image_paths TEXT,
            attachment_name TEXT,
            used_chunks_count INTEGER,
            total_chunks INTEGER,
            tokens_per_second REAL,
            total_tokens INTEGER,
            created_at INTEGER NOT NULL,
            FOREIGN KEY (chat_id) REFERENCES chats(id) ON DELETE CASCADE
          )
        ''');

        await db.execute('''
          CREATE TABLE downloaded_models (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            repo_id TEXT NOT NULL,
            file_name TEXT NOT NULL,
            mmproj_file_name TEXT,
            local_path TEXT,
            mmproj_local_path TEXT,
            size_bytes INTEGER NOT NULL,
            mmproj_size_bytes INTEGER NOT NULL,
            is_uncensored INTEGER NOT NULL,
            is_vision INTEGER NOT NULL,
            quant TEXT NOT NULL,
            chat_template TEXT NOT NULL,
            description TEXT NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  Future<List<ChatSession>> getChats() async {
    final db = await database;
    final rows = await db.query('chats', orderBy: 'updated_at DESC');
    return rows.map(ChatSession.fromMap).toList();
  }

  Future<void> upsertChat(ChatSession chat) async {
    final db = await database;
    await db.insert(
      'chats',
      chat.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteChat(String chatId) async {
    final db = await database;
    await db.delete('messages', where: 'chat_id = ?', whereArgs: [chatId]);
    await db.delete('chats', where: 'id = ?', whereArgs: [chatId]);
  }

  Future<List<ChatMessage>> getMessages(String chatId) async {
    final db = await database;
    final rows = await db.query(
      'messages',
      where: 'chat_id = ?',
      whereArgs: [chatId],
      orderBy: 'created_at ASC',
    );
    return rows.map(ChatMessage.fromMap).toList();
  }

  Future<void> upsertMessage(ChatMessage msg) async {
    final db = await database;
    await db.insert(
      'messages',
      msg.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMessage(String messageId) async {
    final db = await database;
    await db.delete('messages', where: 'id = ?', whereArgs: [messageId]);
  }

  Future<List<LocalModel>> getDownloadedModels() async {
    final db = await database;
    final rows = await db.query('downloaded_models');
    return rows.map(LocalModel.fromMap).toList();
  }

  Future<void> upsertModel(LocalModel model) async {
    final db = await database;
    await db.insert(
      'downloaded_models',
      model.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteModel(String modelId) async {
    final db = await database;
    await db.delete('downloaded_models', where: 'id = ?', whereArgs: [modelId]);
  }
}
