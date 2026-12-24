import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/time/cron.dart';
import 'package:showrunner_flutter/plugins/time/manifest.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/runtime/profile_session.dart';

Stream<RuntimeMap> _listen(String id, RuntimeMap config) => createTimePlugin()
    .triggers
    .firstWhere((trigger) => trigger.triggerId.value == id)
    .listenForRuntime(config)!
    .cast<RuntimeMap>();

void main() {
  for (final (id, config) in <(String, RuntimeMap)>[
    ('timer', {'timer': 'never-started', 'offset': 0}),
    ('repeat', {'delay': 0, 'interval': 3600}),
    ('repeat', {'delay': 3600, 'interval': 3600}),
    ('cron', {'expression': '0 0 1 1 *'}),
  ]) {
    test('$id $config releases its profile session immediately', () async {
      final session = DartProfileSession(
        subscriptions: [_listen(id, config).listen((_) {})],
        listenerRemovers: [],
        onFailure: (_, _) {},
        onDisposed: () {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await session.dispose().timeout(const Duration(seconds: 2));
    });
  }

  test('invalid cron expressions are reported on the stream', () async {
    await expectLater(
      _listen('cron', {'expression': 'nope'}),
      emitsError(isFormatException),
    );
  });

  test('repeat keeps emitting until it is cancelled', () async {
    final events = await _listen('repeat', {
      'delay': 0,
      'interval': 0.1,
    }).take(3).toList().timeout(const Duration(seconds: 5));
    expect(events, hasLength(3));
  });

  test('timer fires once per started generation', () async {
    final plugin = createTimePlugin();
    Future<Object?> run(String id, RuntimeMap config) => plugin.actions
        .firstWhere((action) => action.actionId.value == id)
        .invokeFromRuntime(config, EvaluationContext());
    final events = <RuntimeMap>[];
    final subscription = _listen('timer', {
      'timer': 'round',
      'offset': 0,
    }).listen(events.add);
    addTearDown(subscription.cancel);
    for (var round = 1; round <= 2; round++) {
      await run('toggleTimer', {'timer': 'round', 'on': false});
      await run('setTimer', {'timer': 'round', 'duration': 0.1});
      await run('toggleTimer', {'timer': 'round', 'on': true});
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(events, hasLength(round));
    }
  });

  test('a timer that ended before the profile started stays quiet', () async {
    final plugin = createTimePlugin();
    Future<Object?> run(String id, RuntimeMap config) => plugin.actions
        .firstWhere((action) => action.actionId.value == id)
        .invokeFromRuntime(config, EvaluationContext());
    await run('setTimer', {'timer': 'earlier', 'duration': 0.05});
    await run('toggleTimer', {'timer': 'earlier', 'on': true});
    await Future<void>.delayed(const Duration(milliseconds: 100));

    final events = <RuntimeMap>[];
    final subscription = _listen('timer', {
      'timer': 'earlier',
      'offset': 0,
    }).listen(events.add);
    addTearDown(subscription.cancel);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(events, isEmpty);

    await run('toggleTimer', {'timer': 'earlier', 'on': false});
    await run('setTimer', {'timer': 'earlier', 'duration': 0.05});
    await run('toggleTimer', {'timer': 'earlier', 'on': true});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(events, hasLength(1));
  });

  test('cron weekday ranges may end on Sunday as 7', () {
    expect(CronSchedule.parse('0 0 * * 5-7').daysOfWeek, {5, 6, 0});
    expect(CronSchedule.parse('0 0 * * 7').daysOfWeek, {0});
    expect(CronSchedule.parse('0 0 * * *').daysOfWeek, hasLength(7));
  });

  test('cron matches either restricted day field', () {
    final both = CronSchedule.parse('0 0 1 * 1');
    expect(both.matches(DateTime(2026, 12, 7)), isTrue); // Monday
    expect(both.matches(DateTime(2026, 12, 1)), isTrue); // the first
    expect(both.matches(DateTime(2026, 12, 2)), isFalse);
    final weekday = CronSchedule.parse('0 0 * * 1');
    expect(weekday.matches(DateTime(2026, 12, 1)), isFalse);
  });
}
