import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../schema/data_input.dart';
import '../../schema/json.dart';
import '../../runtime/cancellation.dart';
import '../../runtime/expression.dart';
import '../registry/plugin_contract.dart';
import '../variables/runtime.dart';
import 'contracts.dart';
import 'cron.dart';

const _delaySchema = DartDataInputSchema(
  label: 'Delay',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Duration',
      key: 'duration',
      kind: DartDataInputKind.duration,
      required: true,
      defaultValue: 1,
    ),
  ],
);

const _toggleTimerSchema = DartDataInputSchema(
  label: 'Toggle timer',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Timer',
      key: 'timer',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Start/Stop',
      key: 'on',
      kind: DartDataInputKind.enumeration,
      options: ['true', 'false', 'toggle'],
      required: true,
      defaultValue: true,
    ),
  ],
);

const _timerSchema = DartDataInputSchema(
  label: 'Timer',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Timer',
      key: 'timer',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Duration',
      key: 'duration',
      kind: DartDataInputKind.duration,
      required: true,
      defaultValue: 5,
    ),
  ],
);

const _repeatSchema = DartDataInputSchema(
  label: 'Repeat',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Delay',
      key: 'delay',
      kind: DartDataInputKind.duration,
      defaultValue: 0,
    ),
    DartDataInputSchema(
      label: 'Interval',
      key: 'interval',
      kind: DartDataInputKind.duration,
      required: true,
      defaultValue: 30,
    ),
  ],
);

const _timerTriggerSchema = DartDataInputSchema(
  label: 'Timer trigger',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Timer',
      key: 'timer',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Time remaining offset',
      key: 'offset',
      kind: DartDataInputKind.duration,
      required: true,
      defaultValue: 0,
    ),
  ],
);

DartPluginManifest createTimePlugin({DartVariableRuntime? variableRuntime}) =>
    DartPluginManifest(
      id: PluginId('time'),
      name: 'Time',
      actions: [
        ActionSpec<TimeDelayConfig, Object?>(
          pluginId: PluginId('time'),
          actionId: ActionId('delay'),
          displayName: 'Delay',
          invoke: _delay,
          configSchema: _delaySchema,
          configCodec: timeDelayConfigCodec,
        ),
        ActionSpec<TimeToggleTimerConfig, Object?>(
          pluginId: PluginId('time'),
          actionId: ActionId('toggleTimer'),
          displayName: 'Start or Stop Timer',
          invoke: (config, context) =>
              _toggleTimer(config, context, variableRuntime),
          configSchema: _toggleTimerSchema,
          configCodec: timeToggleTimerConfigCodec,
        ),
        ActionSpec<TimeTimerConfig, Object?>(
          pluginId: PluginId('time'),
          actionId: ActionId('setTimer'),
          displayName: 'Set Timer',
          invoke: (config, context) =>
              _setTimer(config, context, variableRuntime),
          configSchema: _timerSchema,
          configCodec: timeTimerConfigCodec,
        ),
        ActionSpec<TimeTimerConfig, Object?>(
          pluginId: PluginId('time'),
          actionId: ActionId('offsetTimer'),
          displayName: 'Add Time to Timer',
          invoke: (config, context) =>
              _offsetTimer(config, context, variableRuntime),
          configSchema: _timerSchema,
          configCodec: timeTimerConfigCodec,
        ),
        ActionSpec<RuntimeMap, RuntimeMap>(
          pluginId: PluginId('time'),
          actionId: ActionId('currentTime'),
          displayName: 'Get Current Time',
          configSchema: const DartDataInputSchema(
            label: 'Current time',
            kind: DartDataInputKind.object,
          ),
          resultSchema: _currentTimeResult,
          invoke: (_, _) async => _currentTimePayload(DateTime.now().toUtc()),
        ),
      ],
      triggers: [
        TriggerSpec<TimeRepeatConfig, TimeRepeatEvent>(
          pluginId: PluginId('time'),
          triggerId: TriggerId('repeat'),
          displayName: 'Repeating Interval',
          configSchema: _repeatSchema,
          listen: () => const Stream<TimeRepeatEvent>.empty(),
          listenForConfig: _repeatEvents,
          configCodec: timeRepeatConfigCodec,
          eventEncoder: (event) => event.toRuntime(),
        ),
        TriggerSpec<TimeTimerTriggerConfig, TimeTimerEvent>(
          pluginId: PluginId('time'),
          triggerId: TriggerId('timer'),
          displayName: 'Timer Elapsed',
          configSchema: _timerTriggerSchema,
          listen: () => const Stream<TimeTimerEvent>.empty(),
          listenForConfig: (config) => _timerEvents(config, variableRuntime),
          configCodec: timeTimerTriggerConfigCodec,
          eventEncoder: (event) => event.toRuntime(),
        ),
        TriggerSpec<RuntimeMap, RuntimeMap>(
          pluginId: PluginId('time'),
          triggerId: TriggerId('cron'),
          displayName: 'Scheduled Time (Cron)',
          configSchema: const DartDataInputSchema(
            label: 'Cron schedule (5-field)',
            kind: DartDataInputKind.object,
            fields: [
              DartDataInputSchema(
                label: 'Expression (min hour dom mon dow)',
                key: 'expression',
                kind: DartDataInputKind.text,
                required: true,
                defaultValue: '0 * * * *',
              ),
              DartDataInputSchema(
                label: 'Use UTC',
                key: 'utc',
                kind: DartDataInputKind.boolean,
                defaultValue: false,
              ),
            ],
          ),
          listen: () => const Stream<RuntimeMap>.empty(),
          listenForConfig: _cronEvents,
        ),
      ],
    );

final _timers = <String, _TimerValue>{};
final _timerChanges = _TimerChanges();

final class _TimerChanges extends ChangeNotifier {
  void notify() => notifyListeners();
}

const _currentTimeResult = DartDataInputSchema(
  label: 'Returns',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'ISO timestamp',
      key: 'iso',
      kind: DartDataInputKind.text,
    ),
    DartDataInputSchema(
      label: 'Epoch milliseconds',
      key: 'epochMs',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Epoch seconds',
      key: 'epochSeconds',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Year',
      key: 'year',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Month',
      key: 'month',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Day',
      key: 'day',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Hour',
      key: 'hour',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Minute',
      key: 'minute',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Second',
      key: 'second',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Weekday',
      key: 'weekday',
      kind: DartDataInputKind.number,
    ),
  ],
);

RuntimeMap _currentTimePayload(DateTime now) => {
  'iso': now.toIso8601String(),
  'epochMs': now.millisecondsSinceEpoch,
  'epochSeconds': now.millisecondsSinceEpoch ~/ 1000,
  'year': now.year,
  'month': now.month,
  'day': now.day,
  'hour': now.hour,
  'minute': now.minute,
  'second': now.second,
  'weekday': now.weekday % 7,
};

/// Owns timers through a controller so cancelling a trigger releases them
/// immediately. A suspended `async*` body cannot observe cancellation, which
/// would block profile and application shutdown until its next event.
Stream<T> _scheduledEvents<T>(
  void Function() Function(StreamController<T> events) listen,
) {
  late final StreamController<T> events;
  void Function()? release;
  events = StreamController<T>(
    onListen: () {
      try {
        release = listen(events);
      } catch (error, stack) {
        events.addError(error, stack);
      }
    },
    onCancel: () => release?.call(),
  );
  return events.stream;
}

Stream<RuntimeMap> _cronEvents(RuntimeMap config) => _scheduledEvents((events) {
  const minute = Duration.millisecondsPerMinute;
  final schedule = CronSchedule.parse('${config['expression'] ?? ''}'.trim());
  final useUtc = config['utc'] == true;
  Timer? timer;
  late void Function() tick;
  // Each minute is evaluated once even when a timer wakes slightly early.
  void scheduleNext() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final target = (now ~/ minute + 1) * minute;
    void wait() {
      final left = target - DateTime.now().millisecondsSinceEpoch;
      timer = left > 0 ? Timer(Duration(milliseconds: left), wait) : null;
      if (left <= 0) tick();
    }

    wait();
  }

  tick = () {
    final local = DateTime.now();
    final current = useUtc ? local.toUtc() : local;
    scheduleNext();
    if (schedule.matches(current)) events.add(_currentTimePayload(current));
  };
  scheduleNext();
  return () => timer?.cancel();
});

Stream<TimeRepeatEvent> _repeatEvents(TimeRepeatConfig config) =>
    _scheduledEvents((events) {
      final delay = _duration(config.delay);
      final interval = _boundedDuration(
        _duration(config.interval, fallback: 30),
        const Duration(milliseconds: 100),
        const Duration(days: 365),
      );
      Timer? timer;
      void tick() {
        timer = Timer(interval, tick);
        events.add(
          TimeRepeatEvent(timestamp: DateTime.now().toUtc().toIso8601String()),
        );
      }

      timer = Timer(delay.isNegative ? Duration.zero : delay, tick);
      return () => timer?.cancel();
    });

/// Wakes on timer-variable changes and at the configured deadline, without
/// polling persisted variables.
Stream<TimeTimerEvent> _timerEvents(
  TimeTimerTriggerConfig config,
  DartVariableRuntime? variableRuntime,
) => _scheduledEvents((events) {
  final timerName = config.timer?.trim() ?? '';
  final offset = _duration(config.offset);
  Timer? deadline;
  String? firedGeneration;
  var cancelled = false, listening = false;
  _TimerValue? current() => variableRuntime == null
      ? _timers[timerName]
      : _timerValue(variableRuntime.valueOf(timerName));
  void evaluate() {
    if (cancelled || !listening) return;
    deadline?.cancel();
    deadline = null;
    final timer = current();
    final signature = timer?.signature;
    if (timer == null || signature == null || signature == firedGeneration) {
      return;
    }
    final remaining = timer.remaining;
    if (remaining > offset) {
      const minimum = Duration(milliseconds: 1);
      final wait = remaining - offset;
      deadline = Timer(wait < minimum ? minimum : wait, evaluate);
      return;
    }
    firedGeneration = signature;
    events.add(
      TimeTimerEvent(
        timer: timerName,
        offset: offset.inMilliseconds / 1000,
        remaining: remaining.inMilliseconds / 1000,
      ),
    );
  }

  void start() {
    listening = true;
    // A timer that ended earlier is not news to a profile that starts now.
    final timer = current();
    if (timer != null && timer.remaining <= offset) {
      firedGeneration = timer.signature;
    }
    evaluate();
  }

  final changes = variableRuntime ?? _timerChanges;
  changes.addListener(evaluate);
  if (variableRuntime == null) {
    start();
  } else {
    unawaited(
      variableRuntime.ensureLoaded().then<void>(
        (_) => start(),
        onError: (Object error, StackTrace stack) {
          if (!cancelled) events.addError(error, stack);
        },
      ),
    );
  }
  return () {
    cancelled = true;
    changes.removeListener(evaluate);
    deadline?.cancel();
  };
});

Future<Object?> _delay(
  TimeDelayConfig config,
  EvaluationContext context,
) async {
  final seconds = config.duration.toDouble();
  await cancellableDelay(
    Duration(milliseconds: (seconds * 1000).toInt()),
    context.cancellationToken,
  );
  return {'waited': seconds};
}

Future<Object?> _toggleTimer(
  TimeToggleTimerConfig config,
  EvaluationContext context,
  DartVariableRuntime? variableRuntime,
) async {
  final timer = config.timer ?? '';
  if (variableRuntime != null) {
    final definition = await variableRuntime.resolve(timer);
    if (definition == null) return {'timerRunning': false};
    final value = _timerValue(definition.currentValue) ?? _TimerValue();
    final on = config.mode == TimeToggleMode.toggle
        ? !value.running
        : config.mode == TimeToggleMode.enabled;
    value.setRunning(on);
    await variableRuntime.setValue(definition.id, value.toJson());
    _setTimerContext(context, definition.id, value.toJson());
    return {'timerRunning': on};
  }
  final current = _timers.putIfAbsent(timer, _TimerValue.new);
  final on = config.mode == TimeToggleMode.toggle
      ? !current.running
      : config.mode == TimeToggleMode.enabled;
  current.setRunning(on);
  current.generation++;
  _timerChanges.notify();
  return {'timerRunning': on};
}

Future<Object?> _setTimer(
  TimeTimerConfig config,
  EvaluationContext context,
  DartVariableRuntime? variableRuntime,
) async {
  final timer = config.timer ?? '';
  final seconds = config.duration.toDouble();
  if (variableRuntime != null) {
    final definition = await variableRuntime.resolve(timer);
    if (definition == null) return {'timer': timer, 'duration': seconds};
    final value = _timerValue(definition.currentValue) ?? _TimerValue();
    final wasRunning = value.running;
    final duration = Duration(milliseconds: (seconds * 1000).round());
    value.remaining = duration;
    value.endAt = wasRunning ? DateTime.now().add(duration) : null;
    await variableRuntime.setValue(definition.id, value.toJson());
    _setTimerContext(context, definition.id, value.toJson());
    return {'timer': definition.id, 'duration': seconds};
  }
  final value = _timers.putIfAbsent(timer, _TimerValue.new);
  final wasRunning = value.running;
  final duration = Duration(milliseconds: (seconds * 1000).round());
  value.remaining = duration;
  value.endAt = wasRunning ? DateTime.now().add(duration) : null;
  value.generation++;
  _timerChanges.notify();
  return {'timer': timer, 'duration': seconds};
}

Future<Object?> _offsetTimer(
  TimeTimerConfig config,
  EvaluationContext context,
  DartVariableRuntime? variableRuntime,
) async {
  final timer = config.timer ?? '';
  final seconds = config.duration.toDouble();
  if (variableRuntime != null) {
    final definition = await variableRuntime.resolve(timer);
    if (definition == null) return {'timer': timer, 'duration': 0};
    final value = _timerValue(definition.currentValue) ?? _TimerValue();
    final duration = Duration(milliseconds: (seconds * 1000).round());
    if (value.endAt != null) {
      value.endAt = value.endAt!.isAfter(DateTime.now())
          ? value.endAt!.add(duration)
          : DateTime.now().add(duration);
    } else {
      value.remaining += duration;
    }
    await variableRuntime.setValue(definition.id, value.toJson());
    _setTimerContext(context, definition.id, value.toJson());
    return {
      'timer': definition.id,
      'duration': value.remaining.inMilliseconds / 1000,
    };
  }
  final value = _timers.putIfAbsent(timer, _TimerValue.new);
  final wasRunning = value.running;
  final duration =
      value.remaining + Duration(milliseconds: (seconds * 1000).round());
  value.remaining = duration;
  value.endAt = wasRunning ? DateTime.now().add(duration) : null;
  value.generation++;
  _timerChanges.notify();
  return {'timer': timer, 'duration': value.remaining.inMilliseconds / 1000};
}

Duration _duration(Object? value, {double fallback = 0}) {
  final seconds = value is num ? value.toDouble() : double.tryParse('$value');
  return Duration(milliseconds: ((seconds ?? fallback) * 1000).round());
}

Duration _boundedDuration(Duration value, Duration minimum, Duration maximum) {
  if (value < minimum) return minimum;
  if (value > maximum) return maximum;
  return value;
}

final class _TimerValue {
  DateTime? endAt;
  int generation = 0;

  bool get running => endAt != null && endAt!.isAfter(DateTime.now());

  Duration get remaining {
    final end = endAt;
    if (end == null) return _pausedRemaining;
    final value = end.difference(DateTime.now());
    return value.isNegative ? Duration.zero : value;
  }

  set remaining(Duration value) => _pausedRemaining = value;

  Duration _pausedRemaining = Duration.zero;

  /// Starts or stops the timer with the time that is left.
  void setRunning(bool running) {
    final left = remaining;
    endAt = running ? DateTime.now().add(left) : null;
    remaining = left;
  }

  String? get signature => endAt?.millisecondsSinceEpoch.toString();

  JsonMap toJson() => endAt != null
      ? {'endTime': endAt!.millisecondsSinceEpoch}
      : {'remainingTime': remaining.inMilliseconds / 1000};
}

_TimerValue? _timerValue(dynamic raw) {
  if (raw is! Map) return null;
  final timer = _TimerValue();
  final endTime = raw['endTime'];
  if (endTime is num) {
    timer.endAt = DateTime.fromMillisecondsSinceEpoch(endTime.toInt());
    return timer;
  }
  final remainingTime = raw['remainingTime'];
  if (remainingTime is num) {
    timer.remaining = Duration(milliseconds: (remainingTime * 1000).round());
    return timer;
  }
  return timer;
}

void _setTimerContext(EvaluationContext context, String timer, JsonMap value) {
  context.contextState[timer] = value;
  final variables = context.contextState['variables'];
  if (variables is Map) {
    variables[timer] = value;
  } else {
    context.contextState['variables'] = {timer: value};
  }
}
