/// SQLite Schema v1 DDL and maintenance statements aligned with `database.md`.
class DatabaseSchema {
  DatabaseSchema._();

  static const int schemaVersion = 1;

  /// Forbidden key fragments to guarantee no credentials/cookies are persisted.
  static const List<String> forbiddenCredentialKeys = <String>[
    'cookie',
    'password',
    'token',
    'secret',
    'session',
    'netrc',
  ];

  static const List<String> createStatementsV1 = <String>[
    '''
CREATE TABLE IF NOT EXISTS tasks (
  id                  TEXT PRIMARY KEY,
  source_url          TEXT NOT NULL,
  canonical_url       TEXT,
  extractor_key       TEXT,
  engine_id           TEXT NOT NULL,
  media_kind          TEXT NOT NULL
                      CHECK (media_kind IN ('video','audio','image','gallery','playlist')),
  title               TEXT,
  author              TEXT,
  duration_ms         INTEGER,
  thumbnail_url       TEXT,
  format_id           TEXT,
  target_container    TEXT NOT NULL,
  post_process_mode   TEXT NOT NULL DEFAULT 'remuxOnly'
                      CHECK (post_process_mode IN ('none','remuxOnly','transcode')),
  options_json        TEXT NOT NULL DEFAULT '{}',
  output_dir          TEXT NOT NULL,
  output_file_path    TEXT,
  status              TEXT NOT NULL DEFAULT 'queued'
                      CHECK (status IN (
                        'queued','extracting','downloading','post_processing',
                        'paused','completed','failed','canceled'
                      )),
  progress_fraction   REAL DEFAULT 0.0,
  downloaded_bytes    INTEGER DEFAULT 0,
  total_bytes         INTEGER,
  retry_count         INTEGER NOT NULL DEFAULT 0,
  max_retries         INTEGER NOT NULL DEFAULT 3,
  error_code          TEXT,
  error_message       TEXT,
  created_at_ms       INTEGER NOT NULL,
  updated_at_ms       INTEGER NOT NULL,
  started_at_ms       INTEGER,
  completed_at_ms     INTEGER
);
''',
    'CREATE INDEX IF NOT EXISTS idx_tasks_status_created ON tasks (status, created_at_ms ASC);',
    'CREATE INDEX IF NOT EXISTS idx_tasks_updated_desc ON tasks (updated_at_ms DESC);',
    'CREATE INDEX IF NOT EXISTS idx_tasks_extractor ON tasks (extractor_key);',
    '''
CREATE TABLE IF NOT EXISTS task_events (
  id                  INTEGER PRIMARY KEY AUTOINCREMENT,
  task_id             TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  level               TEXT NOT NULL CHECK (level IN ('info','warn','error')),
  stage               TEXT NOT NULL,
  message             TEXT NOT NULL,
  created_at_ms       INTEGER NOT NULL
);
''',
    'CREATE INDEX IF NOT EXISTS idx_task_events_task_time ON task_events (task_id, created_at_ms ASC);',
    '''
CREATE TABLE IF NOT EXISTS app_settings (
  key                 TEXT PRIMARY KEY,
  value_json          TEXT NOT NULL,
  updated_at_ms       INTEGER NOT NULL
);
''',
    '''
CREATE TABLE IF NOT EXISTS engine_versions (
  engine_id           TEXT PRIMARY KEY,
  current_version     TEXT,
  binary_path         TEXT,
  sha256_checksum     TEXT,
  previous_version    TEXT,
  previous_path       TEXT,
  last_checked_at_ms  INTEGER,
  updated_at_ms       INTEGER NOT NULL
);
''',
  ];

  static const String crashRecoverySql = '''
UPDATE tasks
SET status = 'failed',
    error_code = 'interrupted',
    error_message = 'Tác vụ bị gián đoạn khi ứng dụng đóng đột ngột.',
    updated_at_ms = ?
WHERE status IN ('extracting', 'downloading', 'post_processing');
''';
}
