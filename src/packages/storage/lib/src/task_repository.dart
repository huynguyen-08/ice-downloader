import 'app_settings.dart';
import 'task_record.dart';

/// Persistence boundary for download tasks, events, and non-sensitive settings.
abstract class TaskRepository {
  Future<void> initialize();

  /// Marks interrupted in-flight tasks from a previous crash/kill as `failed`.
  Future<int> recoverInterruptedTasks({int? nowMs});

  Future<List<TaskRecord>> listTasks();

  Future<TaskRecord?> getTask(String taskId);

  Future<void> upsertTask(TaskRecord task);

  Future<void> deleteTask(String taskId);

  Future<int> clearCompletedHistory();

  Future<void> appendEvent(TaskEvent event);

  Future<List<TaskEvent>> listEvents(String taskId);

  Future<AppSettings> loadSettings();

  Future<void> saveSettings(AppSettings settings);

  Future<void> close();
}
