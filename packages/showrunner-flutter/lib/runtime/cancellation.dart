import 'dart:async';

final class DartCancellationToken {
  DartCancellationToken({String? id}) : id = id ?? _nextId();

  final String id;
  final List<void Function()> _listeners = [];
  final Completer<void> _cancelled = Completer<void>.sync();
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;
  Future<void> get whenCancelled => _cancelled.future;

  void addListener(void Function() listener) {
    if (_isCancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    final listeners = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in listeners) {
      try {
        listener();
      } on Object {
        // Cancellation must reach every listener even if one cleanup fails.
      }
    }
    // Synchronous whenCancelled continuations may detach abort listeners.
    // Publish completion only after every captured physical abort has begun.
    _cancelled.complete();
  }

  void throwIfCancelled() {
    if (_isCancelled) throw DartCancelledException(id);
  }

  static String _nextId() =>
      'cancel-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';

  static int _counter = 0;
}

Future<void> cancellableDelay(
  Duration duration,
  DartCancellationToken? token,
) async {
  token?.throwIfCancelled();
  if (duration <= Duration.zero) return;
  if (token == null) {
    await Future<void>.delayed(duration);
    return;
  }
  // Both sides release the other: a cancelled wait leaves no timer behind and a
  // finished one leaves no listener on a long-lived token.
  final finished = Completer<void>();
  final timer = Timer(duration, finished.complete);
  void stop() {
    timer.cancel();
    if (!finished.isCompleted) finished.complete();
  }

  token.addListener(stop);
  try {
    await finished.future;
  } finally {
    token.removeListener(stop);
  }
  token.throwIfCancelled();
}

final class DartCancelledException implements Exception {
  const DartCancelledException(this.tokenId);

  final String tokenId;

  @override
  String toString() => 'Dart execution was cancelled ($tokenId).';
}
