import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../models/job.dart';

/// SQLite store for translation jobs and their per-chunk state.
///
/// Uses `sqflite_common_ffi` on desktop (Windows/macOS/Linux) and the native
/// `sqflite` plugin on Android.
class JobStore {
  JobStore({String? databasePath}) : _databasePath = databasePath;

  final String? _databasePath;
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    } else {
      databaseFactory = sqflite.databaseFactorySqflitePlugin;
    }
    final path = _databasePath ??
        p.join(await _defaultDir(), 'subtitle_translator.db');
    return databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE jobs (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              title TEXT NOT NULL,
              source_path TEXT NOT NULL,
              format TEXT NOT NULL DEFAULT 'srt',
              status TEXT NOT NULL DEFAULT 'pending',
              settings_json TEXT NOT NULL,
              glossary_json TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE chunks (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              job_id INTEGER NOT NULL,
              chunk_index INTEGER NOT NULL,
              start_cue INTEGER NOT NULL,
              end_cue INTEGER NOT NULL,
              status TEXT NOT NULL DEFAULT 'pending',
              source_text TEXT NOT NULL,
              translation TEXT,
              memory_note TEXT,
              usage_json TEXT,
              updated_at TEXT NOT NULL,
              FOREIGN KEY(job_id) REFERENCES jobs(id) ON DELETE CASCADE
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_chunks_job ON chunks(job_id, chunk_index)',
          );
        },
      ),
    );
  }

  Future<String> _defaultDir() async {
    try {
      final support = await getApplicationSupportDirectory();
      return await _ensureDir(p.join(support.path, 'subtitle_ai_translator'));
    } catch (_) {
      final home = Platform.environment['HOME'] ?? '.';
      return _ensureDir(p.join(home, '.subtitle_ai_translator'));
    }
  }

  Future<String> _ensureDir(String path) async {
    final dir = Directory(path);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir.path;
  }

  Future<int> insertJob(TranslationJob job) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return db.insert('jobs', {
      'title': job.title,
      'source_path': job.sourcePath,
      'format': job.format,
      'status': job.status.name,
      'settings_json': job.settingsJson,
      'glossary_json': job.glossaryJson,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateJobStatus(int jobId, JobStatus status) async {
    final db = await database;
    await db.update(
      'jobs',
      {
        'status': status.name,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [jobId],
    );
  }

  Future<List<TranslationJob>> listJobs() async {
    final db = await database;
    final rows = await db.query('jobs', orderBy: 'created_at DESC');
    return rows.map(_jobFromRow).toList();
  }

  Future<TranslationJob?> getJob(int id) async {
    final db = await database;
    final rows = await db.query('jobs', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return _jobFromRow(rows.first);
  }

  Future<void> deleteJob(int id) async {
    final db = await database;
    await db.delete('chunks', where: 'job_id = ?', whereArgs: [id]);
    await db.delete('jobs', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> insertChunks(int jobId, List<ChunkRecord> chunks) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final batch = db.batch();
    for (final c in chunks) {
      batch.insert('chunks', {
        'job_id': jobId,
        'chunk_index': c.index,
        'start_cue': c.startCue,
        'end_cue': c.endCue,
        'status': c.status.name,
        'source_text': c.sourceText,
        'translation': c.translation,
        'memory_note': c.memoryNote,
        'usage_json': c.usageJson,
        'updated_at': now,
      });
    }
    final results = await batch.commit(noResult: true);
    return results.length;
  }

  Future<List<ChunkRecord>> listChunks(int jobId) async {
    final db = await database;
    final rows = await db.query(
      'chunks',
      where: 'job_id = ?',
      whereArgs: [jobId],
      orderBy: 'chunk_index ASC',
    );
    return rows.map(_chunkFromRow).toList();
  }

  Future<void> updateChunk(ChunkRecord chunk) async {
    final db = await database;
    await db.update(
      'chunks',
      {
        'status': chunk.status.name,
        'translation': chunk.translation,
        'memory_note': chunk.memoryNote,
        'usage_json': chunk.usageJson,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [chunk.id],
    );
  }

  TranslationJob _jobFromRow(Map<String, dynamic> row) {
    return TranslationJob(
      id: row['id'] as int,
      title: row['title'] as String,
      sourcePath: row['source_path'] as String,
      format: row['format'] as String,
      status: JobStatus.values.firstWhere(
        (s) => s.name == row['status'],
        orElse: () => JobStatus.pending,
      ),
      settingsJson: row['settings_json'] as String,
      glossaryJson: row['glossary_json'] as String?,
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? ''),
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? ''),
    );
  }

  ChunkRecord _chunkFromRow(Map<String, dynamic> row) {
    return ChunkRecord(
      id: row['id'] as int,
      jobId: row['job_id'] as int,
      index: row['chunk_index'] as int,
      startCue: row['start_cue'] as int,
      endCue: row['end_cue'] as int,
      status: ChunkStatus.values.firstWhere(
        (s) => s.name == row['status'],
        orElse: () => ChunkStatus.pending,
      ),
      sourceText: row['source_text'] as String,
      translation: row['translation'] as String?,
      memoryNote: row['memory_note'] as String?,
      usageJson: row['usage_json'] as String?,
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? ''),
    );
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}

/// Serializes a [TokenUsage] to JSON for storage.
String usageToJson(TokenUsage usage) => jsonEncode(usage.toJson());

/// Deserializes a [TokenUsage] from stored JSON.
TokenUsage usageFromJson(String? json) {
  if (json == null) return TokenUsage.zero();
  try {
    return TokenUsage.fromJson(jsonDecode(json) as Map<String, dynamic>);
  } catch (_) {
    return TokenUsage.zero();
  }
}
