import 'queued_automation_source.dart';
import 'snapshot.dart';
import 'trigger_chain.dart';
import '../graph/domain/automation_document.dart';
import 'dart:async';

import '../domain/errors/error.dart';
import '../schema/queue.dart';
import 'action_queue.dart';
import 'expression.dart';

typedef DartQueuedAutomationExecutor =
    Future<Object?> Function(
      AutomationDocument automation,
      EvaluationContext context,
      QueuedGraphExecution item,
    );

typedef DartQueueConfigLoader = Future<QueueConfig?> Function(String queueId);

/// Coordinates the resource-backed action queues used by automation runtime.
///
/// A queue is deliberately separate from the graph runtime: it owns ordering,
/// pause/gap/timeout policy and history, while the executor owns graph
/// execution and provider dependencies. This mirrors the reference runtime's
/// ActionQueue/ActionQueueManager boundary without putting persistence or
/// plugin singletons into graph code.
final class DartAutomationQueueManager {
  DartAutomationQueueManager({
    required DartActionQueue defaultQueue,
    required this.execute,
    this.loadConfig,
  }) : _queues = {'default': defaultQueue};

  final DartQueuedAutomationExecutor execute;
  final DartQueueConfigLoader? loadConfig;
  final Map<String, DartActionQueue> _queues;
  final Map<String, String> _queueNames = {'default': 'Default'};
  final Map<String, Future<DartActionQueue>> _queueLoads = {};
  final Map<String, Future<void>> _drains = {};
  final StreamController<RuntimeMap> _started =
      StreamController<RuntimeMap>.broadcast();
  bool _disposed = false;
  Future<void>? _disposeFuture;
  final _gapWaits = <Completer<void>>{};

  /// Zone that queued each item. One drain serves items from many callers, and
  /// zone values such as the profile a run belongs to must stay with the item.
  final _callers = Expando<({Zone zone, Set<String> triggers})>();

  DartActionQueue get defaultQueue => _queues['default']!;

  Iterable<String> get queueIds => _queues.keys;

  Stream<RuntimeMap> get queueItemStarted => _started.stream;

  DartActionQueue? registeredQueue(String queueId) => _queues[_key(queueId)];

  void register(String queueId, DartActionQueue queue) {
    _ensureOpen();
    final key = _key(queueId);
    if (key.isEmpty || key == 'default') {
      throw ArgumentError.value(queueId, 'queueId');
    }
    final previous = _queues[key];
    if (previous != null && !identical(previous, queue)) {
      throw ArgumentError('Queue is registered more than once: $queueId');
    }
    _queues[key] = queue;
    _queueNames[key] = key;
  }

  Future<DartActionQueue> queueFor(String? queueId) {
    _ensureOpen();
    final key = _key(queueId);
    if (key.isEmpty || key == 'default') return Future.value(defaultQueue);
    final existing = _queues[key];
    if (existing != null) return Future.value(existing);
    final pending = _queueLoads[key];
    if (pending != null) return pending;
    final completion = Completer<DartActionQueue>();
    _queueLoads[key] = completion.future;
    unawaited(
      _loadQueue(key).then<void>(
        completion.complete,
        onError: (Object error, StackTrace stack) =>
            completion.completeError(error, stack),
      ),
    );
    return completion.future;
  }

  Future<DartActionQueue> applyConfig(
    String queueId,
    QueueConfig config,
  ) async {
    final queue = await queueFor(queueId);
    queue
      ..setPaused(config.paused)
      ..defaultGap = config.gap
      ..defaultTimeout = config.timeout;
    if (!config.paused) unawaited(drain(queueId));
    return queue;
  }

  Future<void> setPaused(String queueId, bool paused) async {
    final queue = await queueFor(queueId);
    queue.setPaused(paused);
    if (!paused) await drain(queueId);
  }

  Future<QueuedGraphExecution> enqueue(
    AutomationDocument automation,
    EvaluationContext context, {
    String? queueId,
    RuntimeMap? sourceMetadata,
    String? entryNodeId,
    String? entrySpaceId,
  }) async {
    context.cancellationToken?.throwIfCancelled();
    final metadata = freezeRuntimeMap(sourceMetadata ?? const {});
    final locals = freezeRuntimeMap(context.locals);
    final state = freezeRuntimeMap(context.contextState);
    final queueKey = _key(queueId);
    final queue = await queueFor(queueKey);
    _ensureOpen();
    context.cancellationToken?.throwIfCancelled();
    final traceQueueKey = queueKey.isEmpty ? 'default' : queueKey;
    final source = QueuedAutomationSource(
      document: automation,
      queueId: traceQueueKey,
      queueName: _queueNames[traceQueueKey] ?? traceQueueKey,
      entryNodeId: entryNodeId,
      entrySpaceId: entrySpaceId,
      metadata: metadata,
    ).toWire();
    final item = queue.enqueue(source, state, locals: locals);
    _callers[item] = (zone: Zone.current, triggers: TriggerChain.current);
    unawaited(drain(queueKey));
    return item;
  }

  /// Drains one queue until it is paused or empty.
  ///
  /// Errors are retained on the queue item and do not prevent following queue
  /// items from being processed, matching the desktop queue behavior.
  Future<void> drain(String? queueId) {
    if (_disposed) return Future.value();
    final key = _key(queueId).isEmpty ? 'default' : _key(queueId);
    final existing = _drains[key];
    if (existing != null) return existing;
    // Reserve before loading the queue: even a cached queue lookup yields.
    final completion = Completer<void>();
    _drains[key] = completion.future;
    unawaited(_ownDrain(key, completion));
    return completion.future;
  }

  Future<void> _ownDrain(String key, Completer<void> completion) async {
    Object? failure;
    StackTrace? failureStack;
    try {
      final queue = await queueFor(key);
      do {
        await _drainQueue(key, queue);
        // Enqueue may have run while the previous drain was completing.
      } while (!_disposed && !queue.paused && queue.pending.isNotEmpty);
    } catch (error, stack) {
      if (!_disposed) {
        failure = error;
        failureStack = stack;
      }
    } finally {
      if (identical(_drains[key], completion.future)) _drains.remove(key);
      if (failure == null) {
        completion.complete();
      } else {
        completion.completeError(failure, failureStack!);
      }
    }
  }

  Future<void> dispose() => _disposeFuture ??= _dispose();
  Future<void> _dispose() async {
    _disposed = true;
    for (final wait in _gapWaits.toList()) {
      wait.complete();
    }
    await Future.wait(
      _queues.values.toSet().map(
        (queue) => queue.cancelRunning(reason: 'Application shutdown'),
      ),
    );
    // Pending loads still report their errors to their queueFor/enqueue caller.
    await Future.wait(
      _queueLoads.values.map(
        (load) => load.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      ),
    );
    await Future.wait(_drains.values.toList());
    await Future.wait(_queues.values.toSet().map((queue) => queue.dispose()));
    _queues.clear();
    _queueNames.clear();
    _queueLoads.clear();
    _drains.clear();
    await _started.close();
  }

  Future<DartActionQueue> _loadQueue(String key) async {
    try {
      final config = await loadConfig?.call(key);
      _ensureOpen();
      if (config == null) {
        throw ResourceNotFoundError(
          technicalMessage: 'Action queue resource was not found: $key',
          userMessage:
              'The automation references a queue that no longer exists.',
          operationId: key,
        );
      }
      final queue = DartActionQueue(
        defaultGap: config.gap,
        defaultTimeout: config.timeout,
      )..setPaused(config.paused);
      _queues[key] = queue;
      _queueNames[key] = config.name.isEmpty ? key : config.name;
      return queue;
    } finally {
      // Only in-flight loads belong to teardown. Completed futures can retain
      // an old zone and must not be treated as pending work on shutdown.
      _queueLoads.remove(key);
    }
  }

  Future<void> _drainQueue(String key, DartActionQueue queue) async {
    while (!_disposed && !queue.paused && queue.pending.isNotEmpty) {
      try {
        await queue.processNext((item) async {
          _started.add({
            'queueId': key,
            'queueName': _queueNames[key] ?? key,
            'itemId': item.id,
            'sourceType': item.source['sourceType'] ?? 'automation',
            'sourceId': item.source['sourceId'] ?? item.source['name'] ?? '',
            if (item.source['sourceSubId'] != null)
              'sourceSubId': item.source['sourceSubId'],
            'payload': item.contextState['payload'] is Map
                ? item.contextState['payload']
                : item.contextState,
            if (item.contextState['queuedAt'] != null)
              'queuedAt': item.contextState['queuedAt'],
            'startedAt': item.startedAt?.toIso8601String(),
          });
          final source = QueuedAutomationSource.fromWire(item.source);
          final caller = _callers[item];
          // Errors cannot leave their error zone, so only a caller sharing it
          // can host the run.
          final zone = caller?.zone.errorZone == Zone.current.errorZone
              ? caller!.zone
              : Zone.current;
          return zone.run(
            () => TriggerChain.run(
              caller?.triggers ?? const {},
              () => execute(
                source.document,
                EvaluationContext(
                  locals: copyRuntimeMap(item.locals),
                  contextState: copyRuntimeMap(item.contextState),
                  cancellationToken: queue.runningCancellationToken,
                ),
                item,
              ),
            ),
          );
        }, timeout: queue.defaultTimeout);
      } catch (_) {
        // processNext has already recorded the failure. Continue with the
        // remaining queue items, just as the reference scheduler does.
      }
      if (!_disposed && !queue.paused && queue.pending.isNotEmpty) {
        final gap = queue.defaultGap;
        if (gap > Duration.zero) {
          await _waitGap(gap);
        }
      }
    }
  }

  Future<void> _waitGap(Duration gap) async {
    final wait = Completer<void>();
    final timer = Timer(gap, wait.complete);
    _gapWaits.add(wait);
    try {
      await wait.future;
    } finally {
      timer.cancel();
      _gapWaits.remove(wait);
    }
  }

  String _key(String? queueId) {
    final value = queueId?.trim() ?? '';
    if (value.isEmpty || value == 'default') return value;
    return value.endsWith('.yaml')
        ? value.substring(0, value.length - 5)
        : value;
  }

  void _ensureOpen() {
    if (_disposed) throw StateError('Action queue manager is disposed.');
  }
}
