import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/resource_repository.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/time/manifest.dart';
import 'package:showrunner_flutter/plugins/variables/manifest.dart';
import 'package:showrunner_flutter/plugins/variables/runtime.dart';
import 'package:showrunner_flutter/runtime/cancellation.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/schema/resource.dart';

void main() {
  test('delay observes graph cancellation', () async {
    final token = DartCancellationToken(id: 'time-cancel');
    final action = createTimePlugin().actions.firstWhere(
      (action) => action.actionId.value == 'delay',
    );
    final execution = action.invokeFromRuntime({
      'duration': 10,
    }, EvaluationContext(cancellationToken: token));
    final expectedCancellation = expectLater(
      execution,
      throwsA(isA<DartCancelledException>()),
    );
    await Future<void>.delayed(Duration.zero);
    token.cancel();

    await expectedCancellation;
  });

  test('timer actions operate on persisted Timer variables', () async {
    final root = await Directory.systemTemp.createTemp('showrunner-timers-');
    addTearDown(() => root.delete(recursive: true));
    final directory = Directory('${root.path}/variables');
    await ResourceRepository(directory).save(
      const ResourceData(
        id: 'showTimer',
        config: {
          'name': 'showTimer',
          'type': 'Timer',
          'defaultValue': {'remainingTime': 0},
          'persistent': true,
        },
        state: {
          'value': {'remainingTime': 0},
        },
      ),
    );

    final registry = DartPluginRegistry();
    final runtime = DartVariableRuntime(
      directory: directory,
      onChanged: (id, value) =>
          registry.updateDynamicState('variables', id, value),
    );
    registry.register(createTimePlugin(variableRuntime: runtime));
    registry.register(createVariablesPlugin(variableRuntime: runtime));
    addTearDown(registry.close);
    await registry.start();

    await registry.invokeAction('time', 'setTimer', {
      'timer': 'showTimer',
      'duration': 12,
    });
    expect((runtime.valueOf('showTimer') as Map)['remainingTime'], 12);

    final toggle = await registry.invokeAction('time', 'toggleTimer', {
      'timer': 'showTimer',
      'on': true,
    });
    final running = runtime.valueOf('showTimer') as Map;
    expect((toggle as Map)['timerRunning'], isTrue);
    expect(running['endTime'], isA<num>());
  });

  test('stopping keeps the time left and toggling changes the state', () async {
    final root = await Directory.systemTemp.createTemp('showrunner-timers-');
    addTearDown(() => root.delete(recursive: true));
    final directory = Directory('${root.path}/variables');
    await ResourceRepository(directory).save(
      const ResourceData(
        id: 'round',
        config: {
          'name': 'round',
          'type': 'Timer',
          'defaultValue': {'remainingTime': 60},
          'persistent': true,
        },
        state: {
          'value': {'remainingTime': 60},
        },
      ),
    );
    final runtime = DartVariableRuntime(directory: directory);
    for (final registry in [
      DartPluginRegistry()
        ..register(createTimePlugin(variableRuntime: runtime)),
      DartPluginRegistry()..register(createTimePlugin()),
    ]) {
      addTearDown(registry.close);
      Future<Object?> set(Object on) async =>
          ((await registry.invokeAction('time', 'toggleTimer', {
                'timer': 'round',
                'on': on,
              }))!
              as Map)['timerRunning'];
      await registry.invokeAction('time', 'setTimer', {
        'timer': 'round',
        'duration': 60,
      });
      expect(await set('toggle'), isTrue);
      expect(await set('toggle'), isFalse);
      expect(await set('true'), isTrue);
      expect(await set('false'), isFalse);
      final added = await registry.invokeAction('time', 'offsetTimer', {
        'timer': 'round',
        'duration': 1,
      });
      expect((added! as Map)['duration'], closeTo(61, 2));
    }
    expect((runtime.valueOf('round') as Map)['remainingTime'], closeTo(61, 2));
  });
}
