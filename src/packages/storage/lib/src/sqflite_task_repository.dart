import 'dart:convert';

import 'package:engine_api/engine_api.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'app_settings.dart';
import 'database_schema.dart';
import 'task_record.dart';
import 'task_repository.dart';
import 'task_status.dart';

/// SQLite-backed [TaskRepository] using WAL mode and foreign key enforcement.
class SqfliteTaskRepository implements TaskRepository {
  SqfliteTaskRepository({String dbName = 'app.db'}) : _dbName = dbName;

  final String _dbName;
  Database? _db;

  Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('SqfliteTaskRepository has not been initialized.');
    }
    return db;
  }

  @override
  Future<void> initialize() async {
    if (_db != null) return;
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, _dbName);

    _db = await openDatabase(
      dbPath,
      version: DatabaseSchema.schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON;');
        await db.rawQuery('PRAGMA journal_mode = WAL;');
      },
      onCreate: (db, version) async {
        for (final statement in DatabaseSchema.createStatementsV1) {
          await db.execute(statement);
        }
      },
    );
  }

  @override
  Future<int> recoverInterruptedTasks({int? nowMs}) async {
    final timestamp = nowMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    return _database.rawUpdate(
      DatabaseSchema.crashRecoverySql,
      <Object?>[timestamp],
    );
  }

  @override
  Future<List<TaskRecord>> listTasks() async {
    final rows = await _database.query(
      'tasks',
      orderBy: 'created_at_ms DESC',
    );
    return rows.map(TaskRecord.fromDbMap).toList();
  }

  @override
  Future<TaskRecord?> getTask(String taskId) async {
    final rows = await _database.query(
      'tasks',
      where: 'id = ?',
      whereArgs: <Object?>[taskId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TaskRecord.fromDbMap(rows.first);
  }

  @override
  Future<void> upsertTask(TaskRecord task) async {
    final existing = await getTask(task.id);
    if (existing != null && !existing.status.canTransitionTo(task.status)) {
      throw StateError(
        'Invalid task status transition: ${existing.status.dbValue} -> ${task.status.dbValue}',
      );
    }
    await _database.insert(
      'tasks',
      task.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteTask(String taskId) async {
    await _database.delete(
      'tasks',
      where: 'id = ?',
      whereArgs: <Object?>[taskId],
    );
  }

  @override
  Future<int> clearCompletedHistory() async {
    return _database.delete(
      'tasks',
      where: 'status = ?',
      whereArgs: <Object?>[TaskStatus.completed.dbValue],
    );
  }

  @override
  Future<void> appendEvent(TaskEvent event) async {
    await _database.insert('task_events', event.toDbMap());
    // Keep at most 200 diagnostic events per task as specified in database.md.
    await _database.rawDelete(
      '''
DELETE FROM task_events
WHERE task_id = ?
  AND id NOT IN (
    SELECT id FROM task_events
    WHERE task_id = ?
    ORDER BY created_at_ms DESC, id DESC
    LIMIT 200
  );
''',
      <Object?>[event.taskId, event.taskId],
    );
  }

  @override
  Future<List<TaskEvent>> listEvents(String taskId) async {
    final rows = await _database.query(
      'task_events',
      where: 'task_id = ?',
      whereArgs: <Object?>[taskId],
      orderBy: 'created_at_ms ASC, id ASC',
    );
    return rows.map(TaskEvent.fromDbMap).toList();
  }

  @override
  Future<AppSettings> loadSettings() async {
    final rows = await _database.query('app_settings');
    if (rows.isEmpty) return const AppSettings();

    final map = <String, Object?>{};
    for (final row in rows) {
      final key = row['key'] as String?;
      final valueJson = row['value_json'] as String?;
      if (key != null && valueJson != null) {
        map[key] = jsonDecode(valueJson);
      }
    }

    return AppSettings(
      defaultOutputDir:
          (map['default_output_dir'] as String?) ?? 'Download/IceDownloader',
      outputTreeUri: map['output_tree_uri'] as String?,
      wifiOnly: (map['wifi_only'] as bool?) ?? false,
      rateLimitKbps: (map['rate_limit_kbps'] as num?)?.toInt() ?? 0,
      seedColor:
          (map['seed_color'] as num?)?.toInt() ?? AppSettings.defaultSeedColor,
      notificationsEnabled: (map['notifications_enabled'] as bool?) ?? true,
      language: (map['language'] as String?) ?? 'vi',
      maxConcurrentDownloads:
          (map['max_concurrent_downloads'] as num?)?.toInt() ?? 2,
      defaultVideoContainer:
          (map['default_video_container'] as String?) ?? 'mp4',
      defaultAudioContainer:
          (map['default_audio_container'] as String?) ?? 'm4a',
      defaultPostProcessMode:
          PostProcessMode.fromName(map['default_post_process_mode'] as String?),
      filenameTemplate:
          (map['filename_template'] as String?) ?? '%(title)s [%(id)s].%(ext)s',
      autoRetryNetworkErrors:
          (map['auto_retry_network_errors'] as bool?) ?? true,
      useDynamicColor: (map['use_dynamic_color'] as bool?) ?? true,
      themeMode: (map['theme_mode'] as String?) ?? 'system',
      useAria2: (map['use_aria2'] as bool?) ?? false,
    );
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final entries = <String, Object?>{
      'default_output_dir': settings.defaultOutputDir,
      'output_tree_uri': settings.outputTreeUri,
      'wifi_only': settings.wifiOnly,
      'rate_limit_kbps': settings.rateLimitKbps,
      'seed_color': settings.seedColor,
      'notifications_enabled': settings.notificationsEnabled,
      'language': settings.language,
      'max_concurrent_downloads': settings.maxConcurrentDownloads,
      'default_video_container': settings.defaultVideoContainer,
      'default_audio_container': settings.defaultAudioContainer,
      'default_post_process_mode': settings.defaultPostProcessMode.name,
      'filename_template': settings.filenameTemplate,
      'auto_retry_network_errors': settings.autoRetryNetworkErrors,
      'use_dynamic_color': settings.useDynamicColor,
      'theme_mode': settings.themeMode,
      'use_aria2': settings.useAria2,
    };

    for (final key in entries.keys) {
      final lower = key.toLowerCase();
      for (final forbidden in DatabaseSchema.forbiddenCredentialKeys) {
        if (lower.contains(forbidden)) {
          throw ArgumentError(
              'Refusing to persist forbidden setting key: $key');
        }
      }
    }

    await _database.transaction((txn) async {
      for (final entry in entries.entries) {
        await txn.insert(
          'app_settings',
          <String, Object?>{
            'key': entry.key,
            'value_json': jsonEncode(entry.value),
            'updated_at_ms': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> close() async {
    final db = _db;
    if (db != null) {
      await db.rawQuery('PRAGMA optimize;');
      await db.close();
      _db = null;
    }
  }
}
