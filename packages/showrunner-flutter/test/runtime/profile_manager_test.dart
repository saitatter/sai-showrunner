import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/profile_repository.dart';
import 'package:showrunner_flutter/runtime/profile_manager.dart';
import 'package:showrunner_flutter/runtime/profile_runtime.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import '../support/graph_fixtures.dart';
import 'package:showrunner_flutter/schema/json.dart';
import 'package:showrunner_flutter/schema/profile.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/showrunner/manifest.dart';

void main() {
  test(
    'starts and watches always profiles without opening the editor',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'profile-manager-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final events = StreamController<RuntimeMap>.broadcast();
      addTearDown(events.close);
      var executions = 0;
      final registry = DartPluginRegistry()
        ..register(
          DartPluginManifest(
            id: PluginId('test'),
            name: 'Test',
            actions: [
              ActionSpec<Map<String, dynamic>, Object?>(
                pluginId: PluginId('test'),
                actionId: ActionId('record'),
                invoke: (config, context) async {
                  executions++;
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
      final profile = Profile(
        name: 'Always',
        activationMode: 'always',
        triggers: [
          {
            'id': 'event-trigger',

            'automation': eventFixture(
              id: 'source',
              trigger: 'event',
              nodes: [actionFixture('record')],
              next: 'record',
            ).toJson(),
          },
        ],
        activationCondition: const {},
        activationAutomation: AutomationDocument.empty(),
        deactivationAutomation: AutomationDocument.empty(),
      );
      await ProfileRepository(
        File('${directory.path}/always.yaml'),
      ).save(profile);

      final runtime = DartProfileRuntime(registry: registry);
      final manager = DartProfileLifecycleManager(
        directory: directory,
        runtime: runtime,
      );
      addTearDown(manager.dispose);
      await manager.start();

      expect(runtime.isActive('always.yaml'), isTrue);
      events.add({});
      await Future<void>.delayed(Duration.zero);
      expect(executions, 1);
    },
  );

  test('reconciles conditional profiles when registry state changes', () async {
    final directory = await Directory.systemTemp.createTemp('profile-manager-');
    addTearDown(() => directory.delete(recursive: true));
    final registry = DartPluginRegistry()
      ..register(
        DartPluginManifest(
          id: PluginId('test'),
          name: 'Test',
          states: [
            const StateSpec(
              id: StateId('enabled'),
              displayName: 'Enabled',
              initialValue: false,
            ),
          ],
        ),
      );
    final profile = Profile(
      name: 'Conditional',
      activationMode: 'toggle',
      triggers: const [],
      activationCondition: {
        'type': 'value',
        'operator': 'equal',
        'lhs': {'type': 'state', 'plugin': 'test', 'state': 'enabled'},
        'rhs': {'type': 'value', 'value': true},
      },
      activationAutomation: AutomationDocument.empty(),
      deactivationAutomation: AutomationDocument.empty(),
    );
    await ProfileRepository(
      File('${directory.path}/conditional.yaml'),
    ).save(profile);

    final runtime = DartProfileRuntime(registry: registry);
    final manager = DartProfileLifecycleManager(
      directory: directory,
      runtime: runtime,
    );
    addTearDown(manager.dispose);
    await manager.start();
    expect(runtime.isActive('conditional.yaml'), isFalse);

    registry.updateState('test', 'enabled', true);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(runtime.isActive('conditional.yaml'), isTrue);
  });

  test('publishes trigger changes for an already active profile', () async {
    final directory = await Directory.systemTemp.createTemp('profile-manager-');
    addTearDown(() => directory.delete(recursive: true));
    final registry = DartPluginRegistry();
    final first = Profile(
      name: 'Always',
      activationMode: 'always',
      triggers: [
        {
          'id': 'first-trigger',

          'automation': eventFixture(id: 'source', trigger: 'event').toJson(),
        },
      ],
      activationCondition: const {},
      activationAutomation: AutomationDocument.empty(),
      deactivationAutomation: AutomationDocument.empty(),
    );
    final file = File('${directory.path}/always.yaml');
    await ProfileRepository(file).save(first);
    final notifications = <List<JsonMap>>[];
    final runtime = DartProfileRuntime(registry: registry);
    final manager = DartProfileLifecycleManager(
      directory: directory,
      runtime: runtime,
      onActivityChanged: (id, {active = false, triggers = const []}) {
        if (active) notifications.add(List<JsonMap>.from(triggers));
      },
    );
    addTearDown(manager.dispose);
    await manager.start();
    expect(notifications.single.single['profileTriggerId'], 'first-trigger');

    final second = Profile(
      name: first.name,
      activationMode: first.activationMode,
      triggers: [
        {...first.triggers.single, 'id': 'second-trigger'},
      ],
      activationCondition: first.activationCondition,
      activationAutomation: first.activationAutomation,
      deactivationAutomation: first.deactivationAutomation,
    );
    await ProfileRepository(file).save(second);
    await manager.refresh();

    expect(notifications.last.single['profileTriggerId'], 'second-trigger');
    expect(notifications, hasLength(2));
  });

  test(
    'isolates a profile activation failure from lifecycle startup',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'profile-manager-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final failingAutomation = automationFixture(
        nodes: [
          actionFixture('missing-action', plugin: 'missing', action: 'action'),
        ],
        entryNodeId: 'missing-action',
      );
      await ProfileRepository(File('${directory.path}/broken.yaml')).save(
        Profile(
          name: 'Broken',
          activationMode: 'always',
          triggers: const [],
          activationCondition: const {},
          activationAutomation: failingAutomation,
          deactivationAutomation: AutomationDocument.empty(),
        ),
      );

      final runtime = DartProfileRuntime(registry: DartPluginRegistry());
      final manager = DartProfileLifecycleManager(
        directory: directory,
        runtime: runtime,
      );
      addTearDown(manager.dispose);

      await expectLater(manager.start(), completes);
      expect(runtime.isActive('broken.yaml'), isFalse);
    },
  );

  group('state and manual choices', () {
    late DartPluginRegistry registry;
    late DartProfileRuntime runtime;
    late DartProfileLifecycleManager manager;
    late Directory directory;
    late StreamController<RuntimeMap> events;
    late List<Object?> calls;
    setUp(() async {
      calls = [];
      events = StreamController<RuntimeMap>.broadcast();
      directory = await Directory.systemTemp.createTemp('profile-manager-');
      registry = DartPluginRegistry()
        ..register(createShowRunnerPlugin())
        ..register(
          DartPluginManifest(
            id: PluginId('test'),
            name: 'Test',
            states: [
              for (final id in ['points', 'other'])
                StateSpec(id: StateId(id), displayName: id, initialValue: 0),
            ],
            actions: [
              ActionSpec<RuntimeMap, Object?>(
                pluginId: PluginId('test'),
                actionId: ActionId('record'),
                invoke: (config, _) async => calls.add(config['value']),
              ),
              ActionSpec<RuntimeMap, Object?>(
                pluginId: PluginId('test'),
                actionId: ActionId('stop'),
                invoke: (_, context) async {
                  await runtime.setManagedActive(
                    'p.yaml',
                    (await ProfileRepository(
                      File('${directory.path}/p.yaml'),
                    ).load())!,
                    active: false,
                    context: context,
                  );
                  return null;
                },
              ),
            ],
            triggers: [
              TriggerSpec<RuntimeMap, RuntimeMap>(
                pluginId: PluginId('test'),
                triggerId: TriggerId('chat'),
                displayName: 'Chat',
                listen: () => events.stream,
              ),
            ],
          ),
        );
      runtime = DartProfileRuntime(registry: registry);
      manager = DartProfileLifecycleManager(
        directory: directory,
        runtime: runtime,
      );
    });
    tearDown(() async {
      await manager.dispose();
      await events.close();
      await registry.close();
      await directory.delete(recursive: true);
    });
    JsonMap pointsAtLeast(int value) => {
      'type': 'value',
      'operator': 'greaterThanEq',
      'lhs': {'type': 'state', 'plugin': 'test', 'state': 'points'},
      'rhs': {'type': 'value', 'value': value},
    };
    Future<Profile> start({
      String mode = 'toggle',
      JsonMap condition = const {},
      List<AutomationDocument> triggers = const [],
      AutomationDocument? deactivation,
    }) async {
      final profile = Profile(
        name: 'P',
        activationMode: mode,
        triggers: [
          for (final (index, document) in triggers.indexed)
            {'id': 'trigger-$index', 'automation': document.toJson()},
        ],
        activationCondition: condition,
        activationAutomation: AutomationDocument.empty(),
        deactivationAutomation: deactivation ?? AutomationDocument.empty(),
      );
      await ProfileRepository(File('${directory.path}/p.yaml')).save(profile);
      await manager.start();
      return profile;
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 20));

    test('triggers read current state, not the state at activation', () async {
      await start(
        triggers: [
          eventFixture(
            id: 'chat',
            nodes: [
              actionFixture('a', config: {'value': '{{ test.points }}'}),
            ],
            next: 'a',
          ),
          eventFixture(
            id: 'condition',
            plugin: 'ShowRunner',
            trigger: 'condition',
            config: {'condition': pointsAtLeast(20)},
            nodes: [
              actionFixture('b', config: {'value': 'reached'}),
            ],
            next: 'b',
          ),
        ],
      );
      registry.updateState('test', 'points', 11);
      events.add({});
      await settle();
      expect(calls, [11]);
      registry.updateState('test', 'points', 21);
      await settle();
      expect(calls, [11, 'reached']);
    });

    test('a manual choice holds until the condition changes', () async {
      registry.updateState('test', 'points', 5);
      final profile = await start(condition: pointsAtLeast(5));
      expect(runtime.isActive('p.yaml'), isTrue);
      await runtime.setManagedActive('p.yaml', profile, active: false);
      registry.updateState('test', 'other', 1);
      await settle();
      await manager.refresh();
      expect(runtime.isActive('p.yaml'), isFalse);
      registry.updateState('test', 'points', 0);
      await settle();
      registry.updateState('test', 'points', 5);
      await settle();
      expect(runtime.isActive('p.yaml'), isTrue);
      expect(runtime.hasManagedSession('p.yaml'), isTrue);
    });

    test('a profile can deactivate itself', () async {
      await start(
        triggers: [
          eventFixture(
            id: 'chat',
            nodes: [actionFixture('stop', action: 'stop')],
            next: 'stop',
          ),
        ],
        deactivation: automationFixture(
          nodes: [
            actionFixture('bye', config: {'value': 'bye'}),
          ],
          entryNodeId: 'bye',
        ),
      );
      events.add({});
      await settle();
      expect(runtime.isActive('p.yaml'), isFalse);
      expect(runtime.hasManagedSession('p.yaml'), isFalse);
      expect(calls, ['bye']);
    });

    test('a deleted profile stops reacting and says goodbye', () async {
      await start(
        triggers: [
          eventFixture(
            id: 'chat',
            nodes: [
              actionFixture('a', config: {'value': 'chat'}),
            ],
            next: 'a',
          ),
        ],
        deactivation: automationFixture(
          nodes: [
            actionFixture('bye', config: {'value': 'bye'}),
          ],
          entryNodeId: 'bye',
        ),
      );
      await File('${directory.path}/p.yaml').delete();
      await manager.refresh();
      events.add({});
      await settle();
      expect(calls, ['bye']);
      expect(runtime.isActive('p.yaml'), isFalse);
    });

    test('a deleted manual profile stops reacting', () async {
      final profile = await start(mode: 'manual');
      await runtime.setManagedActive('p.yaml', profile, active: true);
      await manager.refresh();
      expect(runtime.isActive('p.yaml'), isTrue);
      await File('${directory.path}/p.yaml').delete();
      await manager.refresh();
      expect(runtime.isActive('p.yaml'), isFalse);
      expect(runtime.managedProfileIds, isEmpty);
    });
  });
}
