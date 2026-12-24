import 'redaction.dart';
import 'updates.dart';
import 'dart:async';
import 'models.dart';
import 'events.dart';
import 'snapshots.dart';
import 'session.dart';
import 'retention.dart';

final class ExecutionTraceService {
  ExecutionTraceService({
    this.maxRuns = 32,
    this.maxEventsPerRun = 512,
    this.maxNodesPerRun = 1024,
    this.maxEdgesPerRun = 2048,
  }) : _store = TraceRetentionStore(
         maxRuns: maxRuns,
         maxEventsPerRun: maxEventsPerRun,
         maxNodesPerRun: maxNodesPerRun,
         maxEdgesPerRun: maxEdgesPerRun,
       );

  final int maxRuns;
  final int maxEventsPerRun, maxNodesPerRun, maxEdgesPerRun;
  final TraceUpdateStream _events = TraceUpdateStream();
  int get coalescedNotifications => _events.coalesced;
  final TraceRetentionStore _store;
  int _counter = 0;
  bool _disposed = false;

  Stream<ExecutionTraceEvent> get events => _events;

  List<ExecutionTraceRunSnapshot> get snapshots => _store.snapshots;

  /// Metadata of retained runs, oldest first. Prefer it over [snapshots] to
  /// choose a run: a snapshot copies the run's whole history.
  Iterable<ExecutionTraceRunInfo> get infos => _store.infos;

  List<ExecutionTraceRunSnapshot> snapshotsFor(ExecutionTraceSource source) =>
      _snapshotsWhere((info) => source.matches(info.source));

  List<ExecutionTraceRunSnapshot> _snapshotsWhere(
    bool Function(ExecutionTraceRunInfo info) test,
  ) => [
    for (final info in infos)
      if (test(info)) snapshotFor(info.executionId)!,
  ];

  ExecutionTraceRunSnapshot? snapshotFor(String executionId) =>
      _store.snapshotFor(executionId);

  List<ExecutionTraceRunSnapshot> activeFor(ExecutionTraceSource source) =>
      _snapshotsWhere(
        (info) =>
            source.matches(info.source) &&
            info.status == ExecutionTraceRunStatus.running,
      );

  ExecutionTraceSession start({
    required ExecutionTraceMode mode,
    required ExecutionTraceSource source,
    TraceValuePolicy valuePolicy = TraceValuePolicy.metadata,
  }) {
    if (_disposed) throw StateError('Execution trace service is disposed.');
    final id =
        'execution-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
    final now = DateTime.now();
    final info = ExecutionTraceRunInfo(
      executionId: id,
      mode: mode,
      source: source,
      status: ExecutionTraceRunStatus.running,
      startedAt: now,
    );
    _store.create(info);
    final session = ExecutionTraceSession(
      publish: _publish,
      nextSequence: _nextSequence,
      info: info,
      maxNodes: maxNodesPerRun,
      valuePolicy: valuePolicy,
      isRetained: (id) => !_disposed && _store.contains(id),
    );
    _publish(
      ExecutionRunStartedEvent(
        executionId: id,
        seq: _nextSequence(id),
        timestamp: now,
        mode: mode,
        source: source,
      ),
    );
    return session;
  }

  int _nextSequence(String executionId) => _store.nextSequence(executionId);
  void _publish(ExecutionTraceEvent event) {
    if (!_disposed && _store.accept(event)) _events.add(event);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _events.close();
    _store.clear();
  }
}
