/// Finite state machine for persisted download tasks (`tasks.status`).
enum TaskStatus {
  queued('queued'),
  extracting('extracting'),
  downloading('downloading'),
  postProcessing('post_processing'),
  paused('paused'),
  completed('completed'),
  failed('failed'),
  canceled('canceled');

  const TaskStatus(this.dbValue);

  final String dbValue;

  static const Map<TaskStatus, Set<TaskStatus>> _validTransitions =
      <TaskStatus, Set<TaskStatus>>{
    TaskStatus.queued: <TaskStatus>{
      TaskStatus.extracting,
      TaskStatus.downloading,
      TaskStatus.failed,
      TaskStatus.canceled,
    },
    TaskStatus.extracting: <TaskStatus>{
      TaskStatus.downloading,
      TaskStatus.failed,
      TaskStatus.canceled,
    },
    TaskStatus.downloading: <TaskStatus>{
      TaskStatus.postProcessing,
      TaskStatus.completed,
      TaskStatus.paused,
      TaskStatus.failed,
      TaskStatus.canceled,
    },
    TaskStatus.postProcessing: <TaskStatus>{
      TaskStatus.completed,
      TaskStatus.failed,
      TaskStatus.canceled,
    },
    TaskStatus.paused: <TaskStatus>{
      TaskStatus.queued,
      TaskStatus.canceled,
    },
    TaskStatus.completed: <TaskStatus>{},
    TaskStatus.failed: <TaskStatus>{
      TaskStatus.queued,
      TaskStatus.canceled,
    },
    TaskStatus.canceled: <TaskStatus>{
      TaskStatus.queued,
    },
  };

  bool get isActive =>
      this == TaskStatus.queued ||
      this == TaskStatus.extracting ||
      this == TaskStatus.downloading ||
      this == TaskStatus.postProcessing;

  bool canTransitionTo(TaskStatus next) {
    if (this == next) return true;
    return _validTransitions[this]?.contains(next) ?? false;
  }

  static TaskStatus fromDbValue(String? value) {
    for (final status in TaskStatus.values) {
      if (status.dbValue == value) return status;
    }
    return TaskStatus.failed;
  }
}
