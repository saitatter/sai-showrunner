import 'package:showrunner_flutter/domain/chat/configured_chat_action.dart';
import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:showrunner_flutter/persistence/secret_settings_store.dart';
import 'package:showrunner_flutter/schema/resource.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/bootstrap/showrunner_services.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';
import 'package:showrunner_flutter/domain/chat/command.dart';
import 'package:showrunner_flutter/domain/chat/message.dart';
import 'package:showrunner_flutter/persistence/automation_repository.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import '../support/graph_fixtures.dart';
import 'package:showrunner_flutter/app/lifecycle/application_runtime.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'application composition connects filtered chat to the scoped overlay HTTP source',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'services-chat-overlay-',
      );
      final data = ShowRunnerDataService(
        root,
        secretSettings: SecretSettingsStore(
          directory: Directory('${root.path}/secrets'),
          encrypt: (bytes) async => bytes,
          decrypt: (bytes) async => bytes,
        ),
      );
      await data.savePluginSettings('showrunner-flutter', {
        'disabledPlugins': ['obs', 'aitum', 'advss', 'input'],
      });
      await data.storage
          .resource(const ResourceTypeId('Overlay'))
          .save(
            ResourceData(
              id: 'chat-overlay',
              config: {
                'schemaVersion': 1,
                'name': 'Chat',
                'size': {'width': 640, 'height': 360},
                'widgets': [
                  {
                    'id': 'feed',
                    'plugin': 'overlays',
                    'widget': 'chatFeed',
                    'config': {'source': 'unifiedChat', 'fadeTime': 0},
                  },
                ],
              },
            ),
          );
      final services = ShowRunnerServices.create(
        dataService: data,
        onVariableChanged: (_, _) {},
        smokeMode: true,
      );
      final client = HttpOverrides.runWithHttpOverrides(
        () => HttpClient(),
        _LoopbackHttpOverrides(),
      );
      addTearDown(() async {
        client.close(force: true);
        await services.shutdown();
        await root.delete(recursive: true);
      });
      await services.start();
      final presence = await services.overlayPresenceReaderFuture;
      final url = Uri.parse(presence!.browserSourceUrl('chat-overlay'));
      Future<List<dynamic>> read() async {
        final request = await client.getUrl(
          url.resolve('/overlays/chat-overlay/chat/feed'),
        );
        request.headers.set('x-showrunner-overlay', url.fragment);
        final response = await request.close();
        expect(response.statusCode, HttpStatus.ok);
        return jsonDecode(await utf8.decoder.bind(response).join())['messages']
            as List;
      }

      services.chatRuntime.ingest(
        ChatMessage(
          platform: ChatPlatform.twitch,
          id: 'one',
          channelId: 'channel',
          userId: 'viewer',
          userName: 'Viewer',
          text: 'Public feed',
          receivedAt: DateTime.now(),
          source: {'accessToken': 'private-marker'},
        ),
      );
      await services.chatRuntime.filtersSettled;
      final rows = await read();
      expect(rows.single['message'], 'Public feed');
      expect(rows.toString(), isNot(contains('private-marker')));
      services.chatRuntime.clearHistory();
      expect(await read(), isEmpty);
    },
  );

  test(
    'separate application compositions never share active Stream Plan state',
    () async {
      final firstRoot = await Directory.systemTemp.createTemp(
        'services-first-',
      );
      final secondRoot = await Directory.systemTemp.createTemp(
        'services-second-',
      );
      final first = ShowRunnerServices.create(
        dataService: ShowRunnerDataService(firstRoot),
        onVariableChanged: (_, _) {},
        ownedRegistryFactory: () async => DartPluginRegistry(),
      );
      final second = ShowRunnerServices.create(
        dataService: ShowRunnerDataService(secondRoot),
        onVariableChanged: (_, _) {},
        ownedRegistryFactory: () async => DartPluginRegistry(),
      );
      await Future.wait([first.start(), second.start()]);
      first.streamPlans.activate('only-first');
      expect(second.streamPlans.isActive, false);
      await first.shutdown();
      second.streamPlans.activate('second-is-alive');
      expect(second.streamPlans.activePlanId, 'second-is-alive');
      await second.shutdown();
      await firstRoot.delete(recursive: true);
      await secondRoot.delete(recursive: true);
    },
  );

  test(
    'close during plugin start waits and prevents late event producers',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'services-start-close-',
      );
      final entered = Completer<void>(), release = Completer<void>();
      var starts = 0, stops = 0;
      final registry = DartPluginRegistry()
        ..register(
          const DartPluginManifest(id: PluginId('gate'), name: 'Gate'),
          onStart: () async {
            starts++;
            entered.complete();
            await release.future;
          },
          onStop: () async {
            stops++;
          },
        );
      final services = ShowRunnerServices.create(
        dataService: ShowRunnerDataService(root),
        onVariableChanged: (_, _) {},
        ownedRegistryFactory: () async => registry,
      );
      final start = services.start();
      await entered.future;
      final close = services.shutdown();
      release.complete();
      await Future.wait([start, close, services.shutdown()]);
      expect(starts, 1);
      expect(stops, 1);
      expect(services.lifecycleState, ApplicationRuntimeState.stopped);
      expect(services.chatRuntime.messages, isEmpty);
      await expectLater(services.start(), throwsStateError);
      await root.delete(recursive: true);
    },
  );

  test(
    'a failed plugin releases its resources while others keep running',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'services-failed-start-',
      );
      final failure = StateError('Injected startup failure');
      HttpServer? listener;
      var port = 0, failureStops = 0;
      final registry = DartPluginRegistry()
        ..register(
          const DartPluginManifest(id: PluginId('listener'), name: 'Listener'),
          onStart: () async {
            listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
            port = listener!.port;
          },
          onStop: () async {
            await listener?.close(force: true);
          },
        )
        ..register(
          const DartPluginManifest(id: PluginId('failure'), name: 'Failure'),
          onStart: () async => throw failure,
          onStop: () async => failureStops++,
        );
      final services = ShowRunnerServices.create(
        dataService: ShowRunnerDataService(root),
        onVariableChanged: (_, _) {},
        ownedRegistryFactory: () async => registry,
      );
      await services.start();
      expect(services.lifecycleState, ApplicationRuntimeState.running);
      expect(registry.failedPlugins.single.id, const PluginId('failure'));
      expect(registry.lifecycleError(const PluginId('failure')), same(failure));
      expect(failureStops, 1);
      expect(listener, isNotNull);
      await services.shutdown();
      expect(failureStops, 1);
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await probe.close();
      await root.delete(recursive: true);
    },
  );

  test(
    'managed commands run saved graphs through the real queue with event, argument and counter context',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'showrunner-command-graph-',
      );
      final data = ShowRunnerDataService(root);
      await data.savePluginSettings('showrunner-flutter', {
        'disabledPlugins': ['obs', 'aitum', 'advss', 'input'],
      });
      final services = ShowRunnerServices.create(
        dataService: data,
        onVariableChanged: (_, _) {},
        smokeMode: true,
      );
      addTearDown(() async {
        await services.shutdown();
        await root.delete(recursive: true);
      });
      final registry = await services.pluginRegistryFuture;
      var captured = Completer<Map<String, dynamic>>();
      registry.register(
        DartPluginManifest(
          id: const PluginId('capture'),
          name: 'Isolated command capture',
          actions: [
            ActionSpec<Map<String, dynamic>, Object?>(
              pluginId: const PluginId('capture'),
              actionId: const ActionId('receive'),
              invoke: (config, context) async {
                captured.complete(config);
                return null;
              },
            ),
          ],
        ),
      );
      await services.start();
      final automation = eventFixture(
        id: 'event',
        plugin: 'twitch',
        next: 'record',
        nodes: [
          actionFixture(
            'record',
            plugin: 'capture',
            action: 'receive',
            config: {
              'name': '{{ viewerName }}',
              'first': '{{ arguments.0 }}',
              'count': '{{ commandCount }}',
              'text': '{{ trigger.message }}',
            },
          ),
        ],
      );
      await AutomationRepository(
        File('${root.path}/automations/capture.yaml'),
      ).save(automation);
      await services.chatRuntime.commands.save(
        ChatCommand(
          id: 'capture',
          name: 'Capture',
          pattern: '!capture',
          aliases: ['!cap'],
          automationFile: 'capture.yaml',
        ),
      );
      await services.chatRuntime.commands.handle(
        ChatMessage(
          platform: ChatPlatform.youtube,
          id: 'message',
          channelId: 'live',
          userId: 'viewer',
          userName: 'Ada',
          text: '!cap "first argument"',
          receivedAt: DateTime.utc(2026),
        ),
      );
      final result = await captured.future.timeout(const Duration(seconds: 5));
      expect(result, {
        'name': 'Ada',
        'first': 'first argument',
        'count': 1,
        'text': '!cap "first argument"',
      });
      await services.queueManager.drain('default');
      expect(services.actionQueue.history.single.status, 'completed');
      expect(
        services.actionQueue.history.single.source['sourceType'],
        'chat-command',
      );
      expect(
        services.chatRuntime.commands.countersFor('capture').dispatched,
        1,
      );
      captured = Completer<Map<String, dynamic>>();
      await AutomationRepository(
        File('${root.path}/automations/quick.yaml'),
      ).save(
        eventFixture(
          id: 'event',
          plugin: 'twitch',
          next: 'record',
          nodes: [
            actionFixture(
              'record',
              plugin: 'capture',
              action: 'receive',
              config: {
                'scope': '{{ chatActionScope }}',
                'name': '{{ viewerName }}',
                'mode': '{{ actionArguments.mode }}',
                'text': '{{ trigger.message }}',
              },
            ),
          ],
        ),
      );
      await services.chatRuntime.saveActions([
        ConfiguredChatAction(
          id: 'quick',
          label: 'Quick',
          automationFile: 'quick.yaml',
          scope: ChatActionScope.user,
          arguments: {'mode': 'probe'},
        ),
      ]);
      services.chatRuntime.ingest(
        ChatMessage(
          platform: ChatPlatform.twitch,
          id: 'quick-target',
          channelId: 'channel',
          userId: 'viewer',
          userName: 'Ada',
          text: 'Selected message',
          receivedAt: DateTime.now(),
        ),
      );
      await services.chatRuntime.runConfiguredAction(
        'quick',
        platform: ChatPlatform.twitch,
        messageIdentity: services.chatRuntime.messages.single.identity,
      );
      expect(await captured.future.timeout(const Duration(seconds: 5)), {
        'scope': 'user',
        'name': 'Ada',
        'mode': 'probe',
        'text': 'Selected message',
      });
      await services.queueManager.drain('default');
      expect(services.actionQueue.history, hasLength(2));
      expect(
        services.actionQueue.history
            .where((item) => item.source['sourceType'] == 'chat-quick-action')
            .single
            .status,
        'completed',
      );
    },
  );

  test(
    'composes configured runtime services and shuts them down cleanly',
    () async {
      final root = Directory(
        '${Directory.current.path}/.tmp/showrunner-services-test',
      );
      await root.create(recursive: true);
      addTearDown(() => root.delete(recursive: true));
      const inputChannel = MethodChannel('showrunner/input');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(inputChannel, (_) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(inputChannel, null),
      );
      final endpointProbe = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final endpointPort = endpointProbe.port;
      await endpointProbe.close();
      final dataService = ShowRunnerDataService(root);
      await dataService.savePluginSettings('ShowRunner', {
        'port': endpointPort,
      });
      final services = ShowRunnerServices.create(
        dataService: dataService,
        onVariableChanged: (_, _) {},
      );

      await services.start();
      final registry = await services.pluginRegistryFuture;
      expect(registry.findPlugin('obs'), isNotNull);
      expect(registry.findPlugin('twitch'), isNotNull);
      expect(await services.profileManagerFuture, isNotNull);

      await services.shutdown();
      await services.shutdown();
    },
  );
}

// Bypass the widget binding's HTTP stub for this isolated loopback client only.
class _LoopbackHttpOverrides extends HttpOverrides {}
