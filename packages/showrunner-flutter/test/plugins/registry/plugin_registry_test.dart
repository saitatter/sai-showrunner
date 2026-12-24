import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/obs/actions.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_bootstrap.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/domain/errors/error.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_host_context.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_module.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_ui.dart';

void main() {
  test(
    'close waits for a starting module and never starts later modules',
    () async {
      final entered = Completer<void>(), release = Completer<void>();
      final events = <String>[];
      final registry = DartPluginRegistry()
        ..register(
          const DartPluginManifest(id: PluginId('first'), name: 'First'),
          onStart: () async {
            entered.complete();
            await release.future;
            events.add('ready');
          },
          onStop: () async => events.add('stop:first'),
        )
        ..register(
          const DartPluginManifest(id: PluginId('later'), name: 'Later'),
          onStart: () async => events.add('start:later'),
          onStop: () async => events.add('stop:later'),
        );
      final starting = registry.start();
      await entered.future;
      final closing = registry.close();
      release.complete();
      await Future.wait([starting, closing]);
      expect(events, ['ready', 'stop:first']);
      await expectLater(registry.start(), throwsStateError);
    },
  );
  test(
    'disabled plugins do not start workers or stop workers that never started',
    () async {
      final events = <String>[];
      final registry = DartPluginRegistry()
        ..register(
          const DartPluginManifest(id: PluginId('disabled'), name: 'Disabled'),
          onStart: () async => events.add('disabled:start'),
          onStop: () async => events.add('disabled:stop'),
        )
        ..register(
          const DartPluginManifest(id: PluginId('enabled'), name: 'Enabled'),
          onStart: () async => events.add('enabled:start'),
          onStop: () async => events.add('enabled:stop'),
        );
      registry.setPluginEnabled('disabled', false);
      await registry.start();
      await registry.close();
      expect(events, ['enabled:start', 'enabled:stop']);
    },
  );
  test('keeps Flutter UI contributions outside the plugin manifest', () async {
    final registry = DartPluginRegistry()
      ..register(
        const DartPluginManifest(id: PluginId('sample'), name: 'Sample'),
      );
    final contribution = DartFlutterPluginUiContribution(
      builder: (context, host) => const SizedBox.shrink(),
    );

    registry.registerUi('sample', contribution);

    expect(registry.uiFor('sample'), same(contribution));
    expect(
      () => registry.registerUi('unknown', contribution),
      throwsArgumentError,
    );
    expect(
      () => registry.registerUi('sample', contribution),
      throwsArgumentError,
    );
    await registry.close();
    expect(registry.uiFor('sample'), isNull);
    expect(() => registry.registerUi('sample', contribution), throwsStateError);
  });

  test('keeps plugin contract keys typed and collision-safe', () async {
    const obs = PluginId('obs');
    const action = ActionId('scene');
    expect(
      const ActionKey(plugin: PluginId('obs'), action: ActionId('scene')),
      const ActionKey(plugin: obs, action: action),
    );
    expect(
      const TriggerKey(plugin: PluginId('obs'), trigger: TriggerId('scene')),
      isNot(
        const TriggerKey(
          plugin: PluginId('twitch'),
          trigger: TriggerId('scene'),
        ),
      ),
    );

    final registry = DartPluginRegistry();
    registry.register(
      DartPluginManifest(
        id: const PluginId('sample'),
        name: 'Sample',
        actions: [
          ActionSpec<RuntimeMap, String>(
            pluginId: const PluginId('sample'),
            actionId: const ActionId('run'),
            invoke: (config, context) async => 'ok',
          ),
        ],
        triggers: [
          TriggerSpec<RuntimeMap, RuntimeMap>(
            pluginId: const PluginId('sample'),
            triggerId: const TriggerId('event'),
            displayName: 'Event',
            listen: () async* {
              yield {'value': 1};
            },
          ),
        ],
      ),
    );
    expect(
      registry.action(
        const ActionKey(plugin: PluginId('sample'), action: ActionId('run')),
      ),
      isNotNull,
    );
    expect(
      await registry.invokeActionKey(
        const ActionKey(plugin: PluginId('sample'), action: ActionId('run')),
        const {},
      ),
      'ok',
    );
    expect(
      registry.trigger(
        const TriggerKey(
          plugin: PluginId('sample'),
          trigger: TriggerId('event'),
        ),
      ),
      isNotNull,
    );
    expect(
      () => registry.register(
        const DartPluginManifest(id: PluginId('sample'), name: 'Duplicate'),
      ),
      throwsArgumentError,
    );
  });

  test('indexes typed resource contracts and validates their owner', () {
    final registry = DartPluginRegistry();
    final resource = ResourceSpec(
      ownerId: const PluginId('sample'),
      resourceTypeId: const ResourceTypeId('SampleResource'),
      displayName: 'Sample resource',
      storageDirectory: 'samples',
      defaultConfigFactory: (name) => {'name': name},
    );

    registry.register(
      DartPluginManifest(
        id: const PluginId('sample'),
        name: 'Sample',
        resources: [resource],
      ),
    );

    expect(
      registry.resource(const ResourceTypeId('SampleResource')),
      same(resource),
    );
    expect(registry.findResource('SampleResource'), same(resource));
    expect(resource.createDefaultConfig('Demo'), {'name': 'Demo'});
  });

  test(
    'rejects resource ownership mismatches and duplicate resource types',
    () {
      ResourceSpec resource({
        required PluginId owner,
        String type = 'Shared',
      }) => ResourceSpec(
        ownerId: owner,
        resourceTypeId: ResourceTypeId(type),
        displayName: type,
        storageDirectory: type.toLowerCase(),
        defaultConfigFactory: (name) => {'name': name},
      );

      expect(
        () => DartPluginRegistry().register(
          DartPluginManifest(
            id: const PluginId('sample'),
            name: 'Sample',
            resources: [resource(owner: const PluginId('other'))],
          ),
        ),
        throwsArgumentError,
      );

      final registry = DartPluginRegistry()
        ..register(
          DartPluginManifest(
            id: const PluginId('first'),
            name: 'First',
            resources: [resource(owner: const PluginId('first'))],
          ),
        );
      expect(
        () => registry.register(
          DartPluginManifest(
            id: const PluginId('second'),
            name: 'Second',
            resources: [resource(owner: const PluginId('second'))],
          ),
        ),
        throwsArgumentError,
      );
    },
  );

  test('does not partially register an invalid manifest', () {
    final registry = DartPluginRegistry();
    final action = ActionSpec<RuntimeMap, String>(
      pluginId: const PluginId('broken'),
      actionId: const ActionId('run'),
      invoke: (config, context) async => 'ok',
    );

    expect(
      () => registry.register(
        DartPluginManifest(
          id: const PluginId('broken'),
          name: 'Broken',
          actions: [action, action],
        ),
      ),
      throwsArgumentError,
    );
    expect(registry.findPlugin('broken'), isNull);
    expect(registry.findAction('broken', 'run'), isNull);

    registry.register(
      DartPluginManifest(
        id: const PluginId('broken'),
        name: 'Recovered',
        actions: [action],
      ),
    );
    expect(registry.findAction('broken', 'run'), same(action));
  });

  test('bootstraps provider manifests into the Dart registry', () {
    final registry = createDefaultPluginRegistry();

    expect(
      registry.plugins.map((plugin) => plugin.id.value),
      containsAll(<String>[
        'obs',
        'youtube',
        'twitch',
        'discord',
        'bluesky',
        'donordrive',
        'aitum',
        'advss',
        'remote',
        'voicemod',
        'sound',
        'minecraft',
        'http',
        'time',
        'os',
        'random',
        'variables',
        'overlays',
        'spellcast',
        'iot',
        'govee',
        'philips-hue',
        'twinkly',
        'elgato',
        'tplink-kasa',
        'lifx',
        'wyze',
        'dashboards',
        'heartrate',
      ]),
    );
    expect(registry.findAction('obs', 'scene'), isNotNull);
    expect(registry.findAction('youtube', 'sendChatMessage'), isNotNull);
    expect(registry.findAction('twitch', 'chat'), isNotNull);
    expect(registry.findAction('discord', 'discordMessage'), isNotNull);
    expect(registry.findAction('bluesky', 'post'), isNotNull);
    expect(registry.findTrigger('donordrive', 'donation'), isNull);
    expect(registry.findAction('aitum', 'verticalScene'), isNotNull);
    expect(registry.findAction('advss', 'AdvSSMessage'), isNotNull);
    expect(registry.findAction('sound', 'speakTTS'), isNotNull);
    expect(registry.findAction('variables', 'setViewerVar'), isNotNull);
    expect(registry.findAction('variables', 'offsetViewerVar'), isNotNull);
    expect(registry.findAction('moderation', 'moderateChatMessage'), isNotNull);
    expect(registry.findAction('minecraft', 'mineCmd'), isNotNull);
    expect(registry.findAction('http', 'request'), isNotNull);
    expect(registry.findAction('govee', 'setColor'), isNotNull);
    expect(registry.findAction('heartrate', 'startSimulation'), isNotNull);
    expect(registry.findAction('heartrate', 'stopSimulation'), isNotNull);
    expect(registry.findAction('heartrate', 'resetStatistics'), isNotNull);
    expect(registry.uiFor('heartrate'), isNotNull);
    expect(registry.findAction('elgato', 'setLightState'), isNotNull);
    expect(registry.findAction('tplink-kasa', 'setLightState'), isNotNull);
    expect(registry.findAction('lifx', 'setLightState'), isNotNull);
    expect(registry.findAction('wyze', 'setLightState'), isNotNull);
    expect(registry.findPlugin('dashboards'), isNotNull);
    expect(
      registry.plugins
          .expand((plugin) => plugin.resources)
          .map((resource) => resource.resourceTypeId.value),
      containsAll(<String>[
        'Overlay',
        'StreamPlan',
        'Variable',
        'OBSConnection',
        'RCONConnection',
        'TTSVoice',
        'AudioSplitterOutput',
        'SoundOutput',
        'TTSVoiceProvider',
        'CustomTwitchViewerGroup',
        'TwitchAccount',
        'ChannelPointReward',
        'DiscordWebhook',
        'BlueSkyAccount',
        'Dashboard',
        'SpellHook',
        'Light',
        'Plug',
        'Gamepad',
        'WyzeAccount',
      ]),
    );
    expect(
      registry.findResource('Overlay')?.ownerId,
      const PluginId('overlays'),
    );
    expect(
      registry.findResource('StreamPlan')?.createDefaultConfig('Plan'),
      containsPair('name', 'Plan'),
    );
    expect(registry.uiFor('discord'), isNotNull);
    expect(registry.uiFor('input'), isNotNull);
    expect(registry.uiFor('iot'), isNotNull);
    expect(registry.uiFor('minecraft'), isNotNull);
    expect(registry.uiFor('dashboards'), isNotNull);
    expect(registry.uiFor('overlays'), isNotNull);
    expect(registry.uiFor('remote'), isNotNull);
    expect(registry.uiFor('stream-plans'), isNotNull);
    expect(registry.uiFor('sound'), isNotNull);
    expect(registry.uiFor('variables'), isNotNull);
    expect(
      <String>[
        'advss',
        'aitum',
        'donordrive',
        'elgato',
        'govee',
        'http',
        'lifx',
        'os',
        'philips-hue',
        'random',
        'time',
        'tplink-kasa',
        'twinkly',
        'voicemod',
      ].where((pluginId) => registry.uiFor(pluginId) != null),
      containsAll(<String>[
        'advss',
        'aitum',
        'donordrive',
        'elgato',
        'govee',
        'http',
        'lifx',
        'os',
        'philips-hue',
        'random',
        'time',
        'tplink-kasa',
        'twinkly',
        'voicemod',
      ]),
    );
  });

  test('bootstraps and executes the built-in conversion actions', () async {
    final registry = createDefaultPluginRegistry();

    expect(registry.findPlugin('ShowRunner'), isNotNull);
    expect(
      registry
          .findPlugin('ShowRunner')!
          .actions
          .map((action) => action.actionId.value),
      containsAll(<String>[
        'convertNumberToString',
        'convertBooleanToString',
        'convertStringToNumber',
        'convertBooleanToNumber',
        'convertNumberToBoolean',
        'convertStringToBoolean',
        'convertObjectToJsonString',
        'convertArrayToJsonString',
        'convertJsonStringToObject',
        'convertJsonStringToArray',
      ]),
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertNumberToString', {
        'value': 12.5,
      }),
      {'value': '12.5'},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertBooleanToString', {
        'value': false,
      }),
      {'value': 'false'},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertStringToNumber', {
        'value': 'nope',
        'fallback': 7,
      }),
      {'value': 7, 'converted': false},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertBooleanToNumber', {
        'value': true,
      }),
      {'value': 1},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertNumberToBoolean', {
        'value': 0,
      }),
      {'value': false},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertStringToBoolean', {
        'value': 'yes',
        'fallback': false,
      }),
      {'value': true, 'converted': true},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertObjectToJsonString', {
        'value': {'answer': 42},
      }),
      {'value': '{"answer":42}'},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertArrayToJsonString', {
        'value': [1, 2],
      }),
      {'value': '[1,2]'},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertJsonStringToObject', {
        'value': '[1,2]',
      }),
      {'value': <String, dynamic>{}, 'converted': false},
    );
    expect(
      await registry.invokeAction('ShowRunner', 'convertJsonStringToArray', {
        'value': '[1,2]',
      }),
      {
        'value': [1, 2],
        'converted': true,
      },
    );
  });

  test('tracks plugin runtime state and notifies listeners', () {
    final registry = createDefaultPluginRegistry();
    var notifications = 0;
    registry.addListener(() => notifications++);
    expect(registry.stateValues('obs')['connection'], 'unconfigured');
    registry.updateState('obs', 'connection', 'connected');
    expect(registry.stateValues('obs')['connection'], 'connected');
    expect(
      registry.stateContext()['obs'],
      containsPair('connection', 'connected'),
    );
    expect(notifications, 1);
    registry.updateState('obs', 'connection', 'connected');
    expect(notifications, 1);
    registry.setPluginEnabled('obs', false);
    expect(registry.isPluginEnabled('obs'), isFalse);
    expect(notifications, 2);
  });

  test('invokes registered plugin actions directly for UI controls', () async {
    final requests = <String>[];
    final registry = DartPluginRegistry();
    registry.register(
      createObsPlugin(
        CallbackObsTransport((request, data) async {
          requests.add(request);
          return const <String, dynamic>{};
        }),
      ),
    );

    await registry.invokeAction('obs', 'streamStartStop', {
      'streaming': 'toggle',
    });

    expect(requests, ['ToggleStream']);
  });

  test('reports disabled and missing actions with typed errors', () {
    final registry = DartPluginRegistry()
      ..register(
        const DartPluginManifest(id: PluginId('sample'), name: 'Sample'),
      );
    registry.setPluginEnabled('sample', false);

    expect(
      () => registry.invokeAction('sample', 'run', const {}),
      throwsA(isA<PluginConfigurationError>()),
    );
    registry.setPluginEnabled('sample', true);
    expect(
      () => registry.invokeAction('sample', 'run', const {}),
      throwsA(isA<ActionExecutionError>()),
    );
  });

  test('discovers Dart plugin settings, triggers, and health', () async {
    final registry = DartPluginRegistry();
    registry.register(
      DartPluginManifest(
        id: PluginId('sample'),
        name: 'Sample',
        settings: const [
          SettingSpec(
            id: SettingId('token'),
            displayName: 'Token',
            secret: true,
          ),
        ],
        triggers: [
          TriggerSpec<Map<String, dynamic>, Map<String, dynamic>>(
            pluginId: PluginId('sample'),
            triggerId: TriggerId('event'),
            displayName: 'Event',
            listen: () async* {
              yield {'value': 1};
            },
          ),
        ],
      ),
      onHealthCheck: () async => true,
    );

    final trigger = registry.findTrigger('sample', 'event');
    expect(registry.findPlugin('sample')?.settings.single.secret, isTrue);
    expect(await registry.checkHealth('sample'), isTrue);
    expect(await registry.checkHealth('missing'), isFalse);
    expect(await trigger!.listenFromRuntime().first, {'value': 1});
  });

  test('closes registered plugin runtimes', () async {
    var closeCount = 0;
    final registry = DartPluginRegistry()
      ..register(
        DartPluginManifest(id: PluginId('lifecycle'), name: 'Lifecycle'),
        onStop: () async => closeCount++,
      );

    await Future.wait([registry.close(), registry.close()]);

    expect(closeCount, 1);
    expect(
      () => registry.register(
        const DartPluginManifest(id: PluginId('late'), name: 'Late'),
      ),
      throwsStateError,
    );
  });

  test(
    'starts plugin runtimes in registration order and stops them once',
    () async {
      final events = <String>[];
      final registry = DartPluginRegistry()
        ..register(
          DartPluginManifest(id: PluginId('first'), name: 'First'),
          onStart: () async => events.add('start:first'),
          onStop: () async => events.add('stop:first'),
        )
        ..register(
          DartPluginManifest(id: PluginId('second'), name: 'Second'),
          onStart: () async => events.add('start:second'),
          onStop: () async => events.add('stop:second'),
        );

      await Future.wait([registry.start(), registry.start()]);
      await registry.close();

      expect(events, [
        'start:first',
        'start:second',
        'stop:second',
        'stop:first',
      ]);
    },
  );

  test('registers module lifecycle independently from its manifest', () async {
    final events = <String>[];
    final module = _TestPluginModule(events);
    final registry = DartPluginRegistry()..registerModule(module);

    await registry.initialize(
      const DartPluginHostContext(services: {'source': 'test'}),
    );
    await registry.start();
    expect(await module.checkHealth(), const DartPluginHealth.ready());
    expect(await registry.checkHealth('module'), isTrue);
    await registry.close();

    expect(events, ['initialize:test', 'start', 'stop']);
  });

  test('continues shutdown when a module stop hook fails', () async {
    final events = <String>[];
    final registry = DartPluginRegistry()
      ..registerModule(_StopFailureModule(events, 'first', fails: true))
      ..registerModule(_StopFailureModule(events, 'second'));

    await expectLater(registry.close, throwsA(isA<StateError>()));
    expect(events, ['stop:second', 'stop:first']);
  });

  test('shares state views until the plugin itself changes', () {
    final registry = DartPluginRegistry()
      ..register(
        const DartPluginManifest(
          id: PluginId('one'),
          name: 'One',
          states: [
            StateSpec(id: StateId('n'), displayName: 'n', initialValue: 0),
          ],
        ),
      )
      ..register(const DartPluginManifest(id: PluginId('two'), name: 'Two'));
    final before = registry.stateValues('one');
    final context = registry.stateContext()['one'];
    registry.updateDynamicState('two', 'x', [1]);
    expect(registry.stateValues('one'), same(before));
    expect(registry.stateContext()['one'], same(context));
    registry.updateState('one', 'n', 1);
    expect(before['n'], 0);
    expect(context, {'n': 0});
    expect(registry.stateValues('one')['n'], 1);
    expect(registry.stateContext()['one'], {'n': 1});
  });

  test('announces the removal of a state without a value', () {
    final registry = DartPluginRegistry()
      ..register(const DartPluginManifest(id: PluginId('one'), name: 'One'))
      ..updateDynamicState('one', 'empty', null);
    var notified = 0;
    registry.addListener(() => notified++);
    registry
      ..removeDynamicState('one', 'empty')
      ..removeDynamicState('one', 'empty');
    expect(notified, 1);
    expect(registry.stateValues('one'), isEmpty);
  });
}

final class _TestPluginModule implements DartPluginModule {
  _TestPluginModule(this.events);

  final List<String> events;

  @override
  final manifest = const DartPluginManifest(
    id: PluginId('module'),
    name: 'Module',
  );

  @override
  Future<void> initialize(DartPluginHostContext host) async {
    events.add('initialize:${host.service<String>('source')}');
  }

  @override
  Future<void> start() async => events.add('start');

  @override
  Future<void> stop() async => events.add('stop');

  @override
  Future<DartPluginHealth> checkHealth() async =>
      const DartPluginHealth.ready();
}

final class _StopFailureModule implements DartPluginModule {
  _StopFailureModule(this.events, this.id, {this.fails = false});

  final List<String> events;
  final String id;
  final bool fails;

  @override
  DartPluginManifest get manifest =>
      DartPluginManifest(id: PluginId(id), name: id);

  @override
  Future<void> initialize(DartPluginHostContext host) async {}

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {
    events.add('stop:$id');
    if (fails) throw StateError('stop failed: $id');
  }

  @override
  Future<DartPluginHealth> checkHealth() async =>
      const DartPluginHealth.ready();
}
