import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/viewer_data_repository.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/variables/manifest.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/schema/viewer_data.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  test(
    'viewer variable actions support explicit provider and context platform',
    () async {
      final viewers = InMemoryViewerDataRepository();
      await viewers.saveDefinitions(const [
        ViewerVariableDefinition(
          name: 'points',
          type: 'number',
          defaultValue: 0,
        ),
      ]);
      final hub = DartPluginEventHub();
      addTearDown(hub.dispose);
      final registry = DartPluginRegistry();
      registry.register(
        createVariablesPlugin(viewerDataRepository: viewers, eventHub: hub),
      );
      await registry.start();
      addTearDown(registry.close);

      final setResult =
          await registry.invokeAction('variables', 'setViewerVar', {
                'provider': 'youtube',
                'viewer': {'id': 'yt-1', 'displayName': 'YouTube Viewer'},
                'variable': 'points',
                'value': 10,
              }, context: EvaluationContext())
              as RuntimeMap;
      expect(setResult, {
        'provider': 'youtube',
        'viewer': 'yt-1',
        'variable': 'points',
        'value': 10,
      });

      final kickOffset =
          await registry.invokeAction('variables', 'offsetViewerVar', {
                'viewer': {'id': 'kick-7', 'displayName': 'Kick Viewer'},
                'variable': 'points',
                'offset': 5,
              }, context: EvaluationContext(contextState: {'platform': 'kick'}))
              as RuntimeMap;
      expect(kickOffset['provider'], 'kick');
      expect(kickOffset['value'], 5);

      final lookup =
          await registry.invokeAction('variables', 'getViewerVar', {
                'provider': 'youtube',
                'viewer': {'id': 'yt-1'},
                'variable': 'points',
              }, context: EvaluationContext())
              as RuntimeMap;
      expect(lookup, {
        'provider': 'youtube',
        'viewer': 'yt-1',
        'variable': 'points',
        'value': 10,
        'found': true,
      });

      final defaultLookup =
          await registry.invokeAction('variables', 'getViewerVar', {
                'provider': 'twitch',
                'viewer': {'id': 'yt-1'},
                'variable': 'points',
              }, context: EvaluationContext())
              as RuntimeMap;
      expect(defaultLookup['provider'], 'twitch');
      expect(defaultLookup['value'], 0);
    },
  );

  test('viewerDataChanged trigger filters by provider and variable', () async {
    final viewers = InMemoryViewerDataRepository();
    await viewers.saveDefinitions(const [
      ViewerVariableDefinition(name: 'points', type: 'number', defaultValue: 0),
      ViewerVariableDefinition(name: 'rank', type: 'string'),
    ]);
    final hub = DartPluginEventHub();
    addTearDown(hub.dispose);
    final manifest = createVariablesPlugin(
      viewerDataRepository: viewers,
      eventHub: hub,
    );
    final trigger = manifest.triggers.firstWhere(
      (t) => t.triggerId == const TriggerId('viewerDataChanged'),
    );

    final received = <RuntimeMap>[];
    final sub = trigger.listenFromRuntime().listen(received.add);
    addTearDown(sub.cancel);

    hub.emit('viewerDataChanged', {
      'provider': 'kick',
      'id': 'k-1',
      'variable': 'points',
      'value': 42,
    });
    await Future<void>.delayed(Duration.zero);

    expect(received, hasLength(1));
    expect(
      trigger.matchesRuntime({
        'provider': 'kick',
        'variable': 'points',
      }, received.single),
      isTrue,
    );
    expect(
      trigger.matchesRuntime({
        'provider': 'twitch',
        'variable': 'points',
      }, received.single),
      isFalse,
    );
    expect(
      trigger.matchesRuntime({
        'provider': 'kick',
        'variable': 'rank',
      }, received.single),
      isFalse,
    );
  });
}
