import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/domain/chat/message.dart';
import 'package:showrunner_flutter/features/chat/dock_http_handler.dart';
import 'package:showrunner_flutter/graph/execution/execution_visual_adapter.dart';
import 'package:showrunner_flutter/persistence/chat_command_repository.dart';
import 'package:showrunner_flutter/persistence/plugin_data_store.dart';
import 'package:showrunner_flutter/persistence/profile_repository.dart';
import 'package:showrunner_flutter/persistence/resource_repository.dart';
import 'package:showrunner_flutter/persistence/viewer_data_repository.dart';
import 'package:showrunner_flutter/plugins/http/manifest.dart';
import 'package:showrunner_flutter/plugins/overlays/manifest.dart';
import 'package:showrunner_flutter/plugins/overlays/overlay_protocol.generated.dart';
import 'package:showrunner_flutter/plugins/overlays/websocket_bridge.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_bootstrap.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/variables/manifest.dart';
import 'package:showrunner_flutter/plugins/variables/runtime.dart';
import 'package:showrunner_flutter/runtime/action_queue.dart';
import 'package:showrunner_flutter/graph/runtime/graph_execution_engine.dart';
import 'package:showrunner_flutter/runtime/automation_invocation_service.dart';
import 'package:showrunner_flutter/runtime/automation_queue_manager.dart';
import 'package:showrunner_flutter/runtime/cancellation.dart';
import 'package:showrunner_flutter/runtime/chat/command_manager.dart';
import 'package:showrunner_flutter/runtime/chat/emote_catalog.dart';
import 'package:showrunner_flutter/runtime/chat/unified_chat_runtime.dart';
import 'package:showrunner_flutter/runtime/execution_trace.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/runtime/graph_invocation.dart';
import 'package:showrunner_flutter/runtime/profile_manager.dart';
import 'package:showrunner_flutter/runtime/profile_runtime.dart';
import 'package:showrunner_flutter/schema/profile.dart';
import 'package:showrunner_flutter/schema/resource.dart';
import 'package:showrunner_flutter/services/data_service.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

import '../test/support/graph_fixtures.dart';

/// Hot paths outside the graph compiler and VM: profile triggers, state changes,
/// invocation snapshots, traces, overlay state, chat and variables.
/// Timings are JIT wall-clock microseconds; counts are exact.
void main() {
  final report = <Map<String, Object>>[];
  tearDownAll(() async {
    final file = File('../../.tmp/benchmarks/hot-paths.json');
    await file.parent.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
    );
  });

  Future<void> measure(
    String scenario,
    Future<void> Function() operation, {
    int perSample = 1,
    Map<String, Object> extra = const {},
  }) async {
    final samples = <double>[];
    for (var sample = 0; sample < 24; sample++) {
      final watch = Stopwatch()..start();
      for (var i = 0; i < perSample; i++) {
        await operation();
      }
      watch.stop();
      if (sample >= 3) samples.add(watch.elapsedMicroseconds / perSample);
    }
    samples.sort();
    final row = {
      'scenario': scenario,
      'p50Us': samples[10].round(),
      'p95Us': samples[19].round(),
      ...extra,
    };
    report.add(row);
    // Consumed by the documented before/after comparison.
    // ignore: avoid_print
    print('SHOWRUNNER_HOT_PATH_BENCHMARK ${jsonEncode(row)}');
  }

  test('profile state changes and trigger events', () async {
    final events = StreamController<RuntimeMap>.broadcast();
    addTearDown(events.close);
    var executions = 0;
    var expected = 0;
    var settled = Completer<void>();
    final registry = createDefaultPluginRegistry()
      ..register(
        DartPluginManifest(
          id: PluginId('test'),
          name: 'Benchmark',
          states: [
            const StateSpec(
              id: StateId('value'),
              displayName: 'Value',
              initialValue: 0,
            ),
          ],
          actions: [
            ActionSpec<Map<String, dynamic>, Object?>(
              pluginId: PluginId('test'),
              actionId: ActionId('record'),
              invoke: (config, context) async => {'done': true},
            ),
            ActionSpec<Map<String, dynamic>, Object?>(
              pluginId: PluginId('test'),
              actionId: ActionId('finish'),
              invoke: (config, context) async {
                if (++executions == expected) settled.complete();
                return null;
              },
            ),
          ],
          triggers: [
            TriggerSpec<Map<String, dynamic>, Map<String, dynamic>>(
              pluginId: PluginId('test'),
              triggerId: TriggerId('event'),
              displayName: 'Event',
              listen: () => events.stream,
            ),
          ],
        ),
      );
    addTearDown(registry.close);
    var value = 0;
    Future<void> until(int runs, void Function() start) {
      expected = executions + runs;
      settled = Completer<void>();
      start();
      return settled.future;
    }

    // 20 always-active profiles with 5 triggers, one of them a condition that
    // stays false: the cost every unrelated state change pays.
    final idle = {
      for (var i = 0; i < 20; i++)
        'idle-$i.yaml': _profile([
          for (var t = 0; t < 4; t++) _eventDocument('p$i-t$t', 'event', 10),
          _eventDocument(
            'p$i-condition',
            'condition',
            10,
            plugin: 'ShowRunner',
            config: {
              'condition': {
                'type': 'value',
                'operator': 'equal',
                'lhs': {'type': 'state', 'plugin': 'test', 'state': 'value'},
                'rhs': {'type': 'value', 'value': -1},
              },
            },
          ),
        ]),
    };
    final manager = DartProfileLifecycleManager(
      directory: Directory.systemTemp,
      runtime: DartProfileRuntime(registry: registry),
      loadProfiles: () async => [
        for (final entry in idle.entries)
          ProfileCatalogEntry(fileName: entry.key, profile: entry.value),
      ],
    );
    await manager.start();
    await measure('state change, 20 idle profiles', () async {
      registry.updateState('test', 'value', ++value);
      await Future<void>.delayed(Duration.zero);
    }, perSample: 10);
    await manager.dispose();

    final runtime = DartProfileRuntime(registry: registry);
    addTearDown(runtime.dispose);
    final triggered = _profile([_eventDocument('one', 'event', 30)]);
    await runtime.activate('p', triggered);
    final session = runtime.watch('p', triggered);
    await measure(
      'trigger event, 30-node automation',
      () => until(1, () => events.add({'viewer': 'Viewer'})),
      perSample: 10,
    );
    await session.dispose();

    final auto = _profile([
      for (var i = 0; i < 10; i++)
        _eventDocument('auto-$i', 'autoRun', 10, plugin: 'ShowRunner'),
    ]);
    await runtime.activate('auto', auto);
    late DartProfileSession autoSession;
    await until(10, () => autoSession = runtime.watch('auto', auto));
    await measure(
      'Any State Changed, 10 triggers',
      () => until(10, () => registry.updateState('test', 'value', ++value)),
      perSample: 3,
    );
    await autoSession.dispose();
  });

  test('queued invocation snapshots', () async {
    final registry = createDefaultPluginRegistry();
    addTearDown(registry.close);
    for (var i = 0; i < 100; i++) {
      registry.updateDynamicState('variables', 'variable-$i', {
        'entries': [
          for (var j = 0; j < 10; j++) {'name': 'n$j', 'score': j},
        ],
      });
    }
    final queues = DartAutomationQueueManager(
      defaultQueue: DartActionQueue(),
      execute: (_, _, _) async => null,
    );
    addTearDown(queues.dispose);
    final document = automationFixture(
      nodes: [
        actionFixture(
          'a',
          plugin: 'time',
          action: 'delay',
          config: const {'duration': 0},
        ),
      ],
      entryNodeId: 'a',
    );
    final service = AutomationInvocationService(
      engine: CompiledExecutionEngine(),
      registry: () => registry,
      queues: queues,
    );
    Future<void> run() async {
      await service.invokeOrThrow(
        GraphInvocation(
          target: InvocationDocument(document),
          origin: InvocationOrigin.profile,
          sourceId: 'benchmark',
          dispatch: InvocationDispatch.queued,
          context: InvocationContext.capture(
            EvaluationContext(
              contextState: {...registry.stateContext(), 'viewer': 'Viewer'},
            ),
          ),
        ),
      );
      await queues.drain(null);
    }

    for (var i = 0; i < 25; i++) {
      await run();
    }
    final seen = Set<Object>.identity();
    void visit(Object? value) {
      if (value is! Map && value is! List || !seen.add(value!)) return;
      if (value is Map) value.values.forEach(visit);
      if (value is List) value.forEach(visit);
    }

    for (final item in queues.defaultQueue.history) {
      visit(item.contextState);
    }
    await measure(
      'queued invocation, 100 list variables',
      run,
      extra: {'retainedCollectionsIn20Runs': seen.length},
    );
  });

  test('execution trace with an editor open', () async {
    final trace = ExecutionTraceService();
    addTearDown(trace.dispose);
    ExecutionTraceSource source(String id) =>
        ExecutionTraceSource(type: 'automation', id: id, documentId: id);
    Future<void> run(String id) async {
      final session = trace.start(
        mode: ExecutionTraceMode.live,
        source: source(id),
      );
      for (var i = 0; i < 100; i++) {
        final node = ExecutionNodeRef(
          nodeId: 'node-$i',
          scope: const MainGraphScope(),
        );
        session.nodeStarted(node, invocation: 1);
        await null;
        session.nodeCompleted(
          node,
          invocation: 1,
          duration: const Duration(milliseconds: 1),
        );
        await null;
      }
      session.end(ExecutionTraceRunStatus.completed);
    }

    for (var i = 0; i < 32; i++) {
      await run('history-$i');
    }
    final adapter = ExecutionVisualAdapter(
      service: trace,
      source: source('open'),
      documentId: 'open',
    );
    addTearDown(adapter.dispose);
    await measure('100-node run, another graph open', () => run('other'));
    await measure('100-node run, same graph open', () => run('open'));
  });

  test('overlay state broadcast', () async {
    final hub = DartPluginEventHub();
    final registry = createDefaultPluginRegistry(eventHub: hub);
    final names = [for (var i = 0; i < 16; i++) 'state$i'];
    for (final name in names) {
      registry.updateDynamicState('variables', name, 'value of $name');
    }
    final server = DartHttpEndpointService(port: 0);
    await server.start();
    final bridge = DartOverlayWebSocketService(
      server: server,
      eventHub: hub,
      registry: registry,
      viewerDataRepository: InMemoryViewerDataRepository(),
      overlayStore: OverlayResourceStore(
        load: (_) async => ResourceData(
          id: 'probe',
          config: {
            'name': 'Probe',
            'size': {'width': 100, 'height': 100},
            'widgets': [
              {
                'id': 'shader',
                'plugin': 'overlays',
                'widget': 'shaderLayer',
                'config': {
                  'shaderUniformBindings': {
                    for (final name in names)
                      name: {
                        'source': 'state',
                        'plugin': 'variables',
                        'state': name,
                        'path': '',
                      },
                  },
                },
              },
            ],
          },
        ),
        save: (_) async {},
      ),
    );
    final sockets = <WebSocket>[];
    addTearDown(() async {
      for (final socket in sockets) {
        await socket.close();
      }
      await bridge.dispose();
      await server.stop();
      await registry.close();
      await hub.dispose();
    });
    for (var peer = 0; peer < 4; peer++) {
      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${server.boundPort}/overlays/probe/socket',
        headers: {'x-showrunner-overlay': bridge.access.forOverlay('probe')},
      );
      sockets.add(socket);
      var acquired = 0;
      final ready = Completer<void>();
      final configured = Completer<void>();
      socket.listen((raw) {
        final message = decodeOverlayWire(jsonDecode(raw as String), 'probe');
        if (message['requestId'] case final Object id) {
          socket.add(
            jsonEncode(
              encodeOverlayWire({'responseId': id, 'result': null}, 'probe'),
            ),
          );
          if (!configured.isCompleted) configured.complete();
        } else if (++acquired == names.length) {
          ready.complete();
        }
      });
      await configured.future;
      for (final name in names) {
        socket.add(
          jsonEncode(
            encodeOverlayWire({
              'requestId': 'acquire-$name',
              'name': 'overlays_acquireState',
              'args': ['variables', name],
            }, 'probe'),
          ),
        );
      }
      await ready.future;
    }
    var value = 0;
    await measure('unrelated state change, 4 overlays x 16 states', () async {
      registry.updateDynamicState('variables', 'unrelated', ++value);
    }, perSample: 20);
  });

  test('chat', () async {
    final root = await Directory.systemTemp.createTemp('showrunner-bench-');
    final hub = DartPluginEventHub();
    final runtime = UnifiedChatRuntime(
      eventHub: hub,
      dataService: DataService(root),
      registryFuture: Future.value(DartPluginRegistry()),
      commands: ChatCommandManager(
        repository: CommandRepository(root),
        execute: (_, _) async {},
      ),
      emoteCatalog: ChatEmoteCatalog(
        get: (uri) async => uri.host == '7tv.io' && uri.path.contains('/users/')
            ? {
                'emotes': [
                  for (var i = 0; i < 3000; i++)
                    {
                      'name': 'emote$i',
                      'data': {
                        'host': {
                          'url': '//cdn.7tv.app/emote/$i',
                          'files': [
                            {'name': '1x.webp'},
                          ],
                        },
                      },
                    },
                ],
              }
            : const <String, Object?>{},
      ),
    );
    addTearDown(() async {
      await runtime.close();
      await hub.dispose();
      await root.delete(recursive: true);
    });
    await DataService(
      root,
    ).savePluginSettings('twitch', {'broadcasterId': 'channel'});
    await runtime.loadEmotes(ChatPlatform.twitch);
    expect(runtime.emotes, hasLength(greaterThan(3000)));
    var id = 0;
    void ingest() => runtime.ingest(
      ChatMessage(
        platform: ChatPlatform.twitch,
        id: '${id++}',
        channelId: 'channel',
        userId: 'user-${id % 50}',
        userName: 'Viewer ${id % 50}',
        text: 'hello emote${id % 3000} everyone, message number $id',
        receivedAt: DateTime.now(),
      ),
    );
    for (var i = 0; i < 500; i++) {
      ingest();
    }
    await measure('20 visible chat rows, 3,000 emotes', () async {
      final messages = runtime.messages;
      for (var i = 0; i < 20; i++) {
        runtime.messageParts(messages[messages.length - 1 - i]);
      }
    });

    // The dock polls once a second and repeats what the last answer told it.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final dock = ChatDockHttpHandler(
      runtime: runtime,
      root: root,
      port: server.port,
      token: 'benchmark',
    );
    server.listen(dock.handle);
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      dock.close();
      await server.close(force: true);
    });
    String? etag;
    Object? catalog;
    var bytes = 0;
    Future<void> poll() async {
      final request = await client.get('127.0.0.1', server.port, '/api/chat');
      request.headers.set('x-showrunner-chat', 'benchmark');
      if (etag != null) request.headers.set('if-none-match', etag!);
      if (catalog != null) {
        request.headers.set('x-showrunner-catalog', '$catalog');
      }
      final response = await request.close();
      final body = await response.fold(
        <int>[],
        (all, part) => all..addAll(part),
      );
      bytes = body.length;
      etag = response.headers.value('etag');
      if (body.isNotEmpty && catalog == null) {
        catalog = (jsonDecode(utf8.decode(body)) as Map)['catalog'];
      }
    }

    await poll();
    await measure('chat dock poll after a new message', () async {
      ingest();
      await poll();
    });
    report.last['responseBytes'] = bytes;
    await measure('chat dock poll, quiet chat', poll);
    report.last['responseBytes'] = bytes;
  });

  test('variables', () async {
    final root = await Directory.systemTemp.createTemp('showrunner-bench-');
    addTearDown(() => root.delete(recursive: true));
    final repository = ResourceRepository(Directory('${root.path}/variables'));
    for (var i = 0; i < 50; i++) {
      await repository.save(
        ResourceData(
          id: 'variable-$i',
          config: {'type': 'number', 'persistent': true, 'defaultValue': 0},
        ),
      );
    }
    await measure('list 50 resources', () async {
      expect(await repository.list(), hasLength(50));
    });
    final store = SqlitePluginDataStore(root);
    final variables = DartVariableRuntime(
      directory: repository.directory,
      repository: repository,
      valueStore: store.forPlugin(const PluginId('variables')),
    );
    final registry = DartPluginRegistry()
      ..register(createVariablesPlugin(variableRuntime: variables));
    addTearDown(() async {
      await registry.close();
      await variables.close();
      await store.close();
    });
    await variables.load();
    await measure('Add to Variable, 50 variables', () async {
      await registry.invokeAction('variables', 'offset', {
        'variable': 'variable-7',
        'offset': 1,
      });
    });
    expect(variables.valueOf('variable-7'), 24);
  });

  test('cancelled waits', () async {
    var active = 0;
    await runZoned(
      () async {
        for (var i = 0; i < 100; i++) {
          final token = DartCancellationToken();
          final wait = expectLater(
            cancellableDelay(const Duration(hours: 1), token),
            throwsA(isA<DartCancelledException>()),
          );
          token.cancel();
          await wait;
        }
      },
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          if (duration < const Duration(minutes: 1)) {
            return parent.createTimer(zone, duration, callback);
          }
          active++;
          return _CountedTimer(() => active--);
        },
      ),
    );
    final row = {'scenario': '100 cancelled one-hour waits', 'timers': active};
    report.add(row);
    // ignore: avoid_print
    print('SHOWRUNNER_HOT_PATH_BENCHMARK ${jsonEncode(row)}');
  });
}

final class _CountedTimer implements Timer {
  _CountedTimer(this._onCancel);
  final void Function() _onCancel;
  @override
  bool isActive = true;
  @override
  int get tick => 0;
  @override
  void cancel() {
    if (!isActive) return;
    isActive = false;
    _onCancel();
  }
}

AutomationDocument _eventDocument(
  String id,
  String trigger,
  int actions, {
  String plugin = 'test',
  Map<String, dynamic> config = const {},
}) => eventFixture(
  id: id,
  plugin: plugin,
  trigger: trigger,
  config: config,
  nodes: [
    for (var i = 0; i < actions - 1; i++) actionFixture('$id-$i'),
    actionFixture('$id-${actions - 1}', action: 'finish'),
  ],
  connections: [
    for (var i = 0; i < actions - 1; i++)
      controlFixture('$id-edge-$i', '$id-$i', '$id-${i + 1}'),
  ],
  next: '$id-0',
);

Profile _profile(List<AutomationDocument> events) => Profile(
  name: 'Benchmark',
  activationMode: 'always',
  triggers: [
    for (final (index, document) in events.indexed)
      {'id': 'event-$index', 'automation': document.toJson()},
  ],
  activationCondition: const {},
  activationAutomation: AutomationDocument.empty(),
  deactivationAutomation: AutomationDocument.empty(),
);
