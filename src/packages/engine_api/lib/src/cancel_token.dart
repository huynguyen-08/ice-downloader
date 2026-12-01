/// Cooperative cancellation signal passed to extraction operations.
class CancelToken {
  bool _isCanceled = false;
  final List<void Function()> _listeners = <void Function()>[];

  /// Whether cancellation has been requested.
  bool get isCanceled => _isCanceled;

  /// Requests cancellation and notifies registered listeners once.
  void cancel() {
    if (_isCanceled) return;
    _isCanceled = true;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  /// Registers [listener] to run immediately if already canceled or upon cancel.
  void addListener(void Function() listener) {
    if (_isCanceled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }
}
