import 'dart:async';

/// The triggers whose automations led to the code that is running now.
///
/// A trigger that reacts to state changes must not react to changes its own
/// automation makes, directly or through other triggers: that would never end.
/// The chain counts only while its run lasts. Connections and timers opened by
/// an action keep the zone of that run, but what they report later is news.
final class TriggerChain {
  TriggerChain._(this._triggers);

  static const _zoneKey = #triggerChain;
  final Set<String> _triggers;
  bool _running = true;

  /// Triggers that caused the current code, or none outside of a run.
  static Set<String> get current {
    final chain = Zone.current[_zoneKey];
    return chain is TriggerChain && chain._running
        ? chain._triggers
        : const <String>{};
  }

  /// Runs [body] as a consequence of [triggers].
  static Future<T> run<T>(Set<String> triggers, Future<T> Function() body) {
    final chain = TriggerChain._(triggers);
    return runZoned(
      body,
      zoneValues: {_zoneKey: chain},
    ).whenComplete(() => chain._running = false);
  }
}
