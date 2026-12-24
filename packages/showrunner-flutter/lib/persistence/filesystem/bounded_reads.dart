/// Runs [action] for every item, a few at a time. Catalogs hold many small files
/// whose reads mostly wait for the disk, while each one keeps a lock file open.
Future<void> forEachBounded<T>(
  Iterable<T> items,
  Future<void> Function(T item) action, {
  int concurrency = 8,
}) async {
  final remaining = items.iterator;
  Future<void> work() async {
    while (remaining.moveNext()) {
      await action(remaining.current);
    }
  }

  await Future.wait([for (var i = 0; i < concurrency; i++) work()]);
}
