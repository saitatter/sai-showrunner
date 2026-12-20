import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/dashboards/manifest.dart';
import 'package:showrunner_flutter/plugins/overlays/manifest.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/showrunner/manifest.dart';
import 'package:showrunner_flutter/plugins/time/cron.dart';
import 'package:showrunner_flutter/plugins/time/manifest.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  test('CronSchedule parses 5-field expressions and matches DateTimes', () {
    final everyFive = CronSchedule.parse('*/5 9-17 * * 1-5');
    // Wednesday 2026-12-16 10:15
    expect(everyFive.matches(DateTime(2026, 12, 16, 10, 15)), isTrue);
    expect(everyFive.matches(DateTime(2026, 12, 16, 10, 16)), isFalse);
    // Sunday 2026-12-20 10:15
    expect(everyFive.matches(DateTime(2026, 12, 20, 10, 15)), isFalse);

    expect(
      matchesCronExpression('0 0 1 1 *', DateTime(2026, 1, 1, 0, 0)),
      isTrue,
    );
    expect(() => CronSchedule.parse('invalid'), throwsFormatException);
    expect(() => CronSchedule.parse('99 * * * *'), throwsFormatException);
  });

  test(
    'ShowRunner math, stringOp, listOp and time currentTime work as expected',
    () async {
      final registry = DartPluginRegistry()
        ..register(createShowRunnerPlugin())
        ..register(createTimePlugin());
      await registry.start();
      addTearDown(registry.close);

      expect(
        await registry.invokeAction('ShowRunner', 'math', {
          'operation': 'clamp',
          'a': 150,
          'min': 0,
          'max': 100,
        }, context: EvaluationContext()),
        {'value': 100.0, 'operation': 'clamp'},
      );
      expect(
        await registry.invokeAction('ShowRunner', 'math', {
          'operation': 'add',
          'a': 12.5,
          'b': 7.5,
        }, context: EvaluationContext()),
        {'value': 20.0, 'operation': 'add'},
      );

      expect(
        await registry.invokeAction('ShowRunner', 'stringOp', {
          'operation': 'replace',
          'text': 'hello world',
          'pattern': 'world',
          'replacement': 'chat',
        }, context: EvaluationContext()),
        {'value': 'hello chat'},
      );
      expect(
        await registry.invokeAction('ShowRunner', 'stringOp', {
          'operation': 'regexMatch',
          'text': 'score: 42',
          'pattern': r'score:\s+(\d+)',
        }, context: EvaluationContext()),
        {
          'matched': true,
          'value': 'score: 42',
          'groups': ['42'],
        },
      );

      expect(
        await registry.invokeAction('ShowRunner', 'listOp', {
          'operation': 'append',
          'items': ['a', 'b'],
          'value': 'c',
        }, context: EvaluationContext()),
        {
          'value': ['a', 'b', 'c'],
        },
      );
      expect(
        await registry.invokeAction('ShowRunner', 'listOp', {
          'operation': 'getAt',
          'items': ['a', 'b'],
          'index': 1,
        }, context: EvaluationContext()),
        {'value': 'b', 'found': true},
      );

      final timeResult =
          await registry.invokeAction(
                'time',
                'currentTime',
                {},
                context: EvaluationContext(),
              )
              as RuntimeMap;
      expect(timeResult['iso'], isA<String>());
      expect(timeResult['epochMs'], isA<int>());
    },
  );

  test(
    'overlays clearAlertQueue/overlayConnected and dashboards updateButton emit events',
    () async {
      final hub = DartPluginEventHub();
      addTearDown(hub.dispose);
      final overlaysManifest = createOverlaysPlugin(eventHub: hub);
      final registry = DartPluginRegistry()
        ..register(overlaysManifest)
        ..register(createDashboardPlugin(eventHub: hub));
      await registry.start();
      addTearDown(registry.close);

      final broadcasts = <RuntimeMap>[];
      final bSub = hub.stream(OverlayEventIds.broadcast).listen(broadcasts.add);
      addTearDown(bSub.cancel);

      await registry.invokeAction('overlays', 'clearAlertQueue', {
        'overlayId': 'main',
      }, context: EvaluationContext());
      await Future<void>.delayed(Duration.zero);
      expect(broadcasts.single['type'], 'alert.clear');

      final buttonEvents = <RuntimeMap>[];
      final dSub = hub
          .stream('dashboardButtonUpdated')
          .listen(buttonEvents.add);
      addTearDown(dSub.cancel);

      await registry.invokeAction('dashboards', 'updateButton', {
        'dashboardId': 'deck',
        'buttonId': 'mute',
        'label': 'Muted',
        'enabled': false,
      }, context: EvaluationContext());
      await Future<void>.delayed(Duration.zero);
      expect(buttonEvents.single['label'], 'Muted');
      expect(buttonEvents.single['enabled'], isFalse);

      final trigger = overlaysManifest.triggers.firstWhere(
        (t) => t.triggerId == const TriggerId('overlayConnected'),
      );
      final connected = <RuntimeMap>[];
      final cSub = trigger.listenFromRuntime().listen(connected.add);
      addTearDown(cSub.cancel);
      hub.emit('overlayConnection', {'overlayId': 'main', 'connected': true});
      await Future<void>.delayed(Duration.zero);
      expect(connected, hasLength(1));
      expect(
        trigger.matchesRuntime({'overlayId': 'main'}, connected.single),
        isTrue,
      );
      expect(
        trigger.matchesRuntime({'overlayId': 'other'}, connected.single),
        isFalse,
      );
    },
  );
}
