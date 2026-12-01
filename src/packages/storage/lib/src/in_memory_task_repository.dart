import 'app_settings.dart';
import 'task_record.dart';
import 'task_repository.dart';
import 'task_status.dart';

/// Pure Dart in-memory [TaskRepository] for unit tests and ephemeral runs.
class InMemoryTaskRepository implements TaskRepository {
  final Map<String, TaskRecord> _tasks = <String, TaskRecord>{};
  final Map<String, List<TaskEvent>> _events = <String, List<TaskEvent>>{};
  AppSettings _settings = const AppSettings();

  @override
  Future<void> initialize() async {}

  @override
  Future<int> recoverInterruptedTasks({int? nowMs}) async {
    final timestamp = nowMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    var recovered = 0;
    for (final entry in _tasks.entries.toList()) {
      final status = entry.value.status;
      if (status == TaskStatus.extracting ||
          status == TaskStatus.downloading ||
          status == TaskStatus.postProcessing) {
        _tasks[entry.key] = entry.value.copyWith(
          status: TaskStatus.failed,
          errorCode: 'interrupted',
          errorMessage: 'Tác vụ bị gián đoạn khi ứng dụng đóng đột ngột.',
          updatedAtMs: timestamp,
        );
        recovered += 1;
      }
    }
    return recovered;
  }

  @override
  Future<List<TaskRecord>> listTasks() async {
    final items = _tasks.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return items;
  }

  @override
  Future<TaskRecord?> getTask(String taskId) async => _tasks[taskId];

  @override
  Future<void> upsertTask(TaskRecord task) async {
    final existing = _tasks[task.id];
    if (existing != null && !existing.status.canTransitionTo(task.status)) {
      throw StateError(
        'Invalid task status transition: ${existing.status.dbValue} -> ${task.status.dbValue}',
      );
    }
    _tasks[task.id] = task;
  }

  @override
  Future<void> deleteTask(String taskId) async {
    _tasks.remove(taskId);
    _events.remove(taskId);
  }

  @override
  Future<int> clearCompletedHistory() async {
    final completedIds = _tasks.values
        .where((t) => t.status == TaskStatus.completed)
        .map((t) => t.id)
        .toList();
    for (final id in completedIds) {
      _tasks.remove(id);
      _events.remove(id);
    }
    return completedIds.length;
  }

  @override
  Future<void> appendEvent(TaskEvent event) async {
    final list = _events.putIfAbsent(event.taskId, () => <TaskEvent>[]);
    list.add(event);
    if (list.length > 200) {
      list.removeRange(0, list.length - 200);
    }
  }

  @override
  Future<List<TaskEvent>> listEvents(String taskId) async =>
      List<TaskEvent>.unmodifiable(_events[taskId] ?? const <TaskEvent>[]);

  @override
  Future<AppSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }

  @override
  Future<void> close() async {}
}
