import 'package:engine_api/engine_api.dart';
import 'package:storage/storage.dart';
import 'package:test/test.dart';

void main() {
  group('TaskStatus & InMemoryTaskRepository', () {
    test('enforces valid finite state machine transitions', () {
      expect(TaskStatus.queued.canTransitionTo(TaskStatus.downloading), isTrue);
      expect(
        TaskStatus.downloading.canTransitionTo(TaskStatus.postProcessing),
        isTrue,
      );
      expect(
        TaskStatus.completed.canTransitionTo(TaskStatus.downloading),
        isFalse,
      );
    });

    test('recovers interrupted tasks on startup', () async {
      final repo = InMemoryTaskRepository();
      await repo.initialize();

      await repo.upsertTask(
        const TaskRecord(
          id: 'inflight',
          sourceUrl: 'https://youtu.be/abc',
          engineId: 'yt-dlp',
          mediaKind: MediaKind.video,
          targetContainer: 'mp4',
          outputDir: 'Download/FaltCaltDownloader',
          status: TaskStatus.downloading,
          createdAtMs: 100,
          updatedAtMs: 100,
        ),
      );

      final recoveredCount = await repo.recoverInterruptedTasks(nowMs: 500);
      expect(recoveredCount, 1);

      final task = await repo.getTask('inflight');
      expect(task?.status, TaskStatus.failed);
      expect(task?.errorCode, 'interrupted');
      expect(task?.updatedAtMs, 500);
    });

    test('schema v1 defines all core tables without credential columns', () {
      final ddl = DatabaseSchema.createStatementsV1.join('\n').toLowerCase();
      expect(ddl.contains('create table if not exists tasks'), isTrue);
      expect(ddl.contains('create table if not exists task_events'), isTrue);
      expect(ddl.contains('create table if not exists app_settings'), isTrue);
      expect(ddl.contains('create table if not exists engine_versions'), isTrue);
      expect(ddl.contains('cookie'), isFalse);
      expect(ddl.contains('password'), isFalse);
    });
  });
}
