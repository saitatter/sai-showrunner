import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/obs/actions.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  test(
    'OBS read, preview scene and pause/resume actions invoke expected requests',
    () async {
      final calls = <(String, RuntimeMap)>[];
      final transport = CallbackObsTransport((request, data) async {
        calls.add((request, data));
        return switch (request) {
          'GetCurrentProgramScene' => {'currentProgramSceneName': 'Gaming'},
          'GetSceneList' => {
            'currentProgramSceneName': 'Gaming',
            'currentPreviewSceneName': 'BRB',
            'scenes': [
              {'sceneName': 'Intro'},
              {'sceneName': 'Gaming'},
              {'sceneName': 'BRB'},
            ],
          },
          _ => {},
        };
      });
      final registry = DartPluginRegistry();
      registry.register(createObsPlugin(transport));
      await registry.start();
      addTearDown(registry.close);

      final current = await registry.invokeAction(
        'obs',
        'getCurrentScene',
        {},
        context: EvaluationContext(),
      );
      expect(current, {'scene': 'Gaming'});

      final scenes = await registry.invokeAction(
        'obs',
        'getSceneList',
        {},
        context: EvaluationContext(),
      );
      expect(scenes, {
        'currentScene': 'Gaming',
        'previewScene': 'BRB',
        'scenes': ['Intro', 'Gaming', 'BRB'],
      });

      await registry.invokeAction('obs', 'setPreviewScene', {
        'scene': 'Intro',
      }, context: EvaluationContext());
      await registry.invokeAction('obs', 'pauseResumeRecord', {
        'paused': true,
      }, context: EvaluationContext());
      await registry.invokeAction('obs', 'pauseResumeRecord', {
        'paused': false,
      }, context: EvaluationContext());

      expect(calls.map((c) => c.$1).toList(), [
        'GetCurrentProgramScene',
        'GetSceneList',
        'SetCurrentPreviewScene',
        'PauseRecord',
        'ResumeRecord',
      ]);
    },
  );

  test(
    'OBS WebSocket v5 triggers receive and filter obsVendorEvent payloads',
    () async {
      final hub = DartPluginEventHub();
      addTearDown(hub.dispose);
      final manifest = createObsPlugin(
        CallbackObsTransport((_, _) async => {}),
        eventHub: hub,
      );

      DartTriggerContract triggerOf(String id) =>
          manifest.triggers.firstWhere((t) => t.triggerId == TriggerId(id));

      final sceneEvents = <RuntimeMap>[];
      final sceneSub = triggerOf(
        'sceneChanged',
      ).listenFromRuntime().listen(sceneEvents.add);
      addTearDown(sceneSub.cancel);

      final streamEvents = <RuntimeMap>[];
      final streamSub = triggerOf(
        'streamStateChanged',
      ).listenFromRuntime().listen(streamEvents.add);
      addTearDown(streamSub.cancel);

      hub.emit('obsVendorEvent', {
        'eventType': 'CurrentProgramSceneChanged',
        'sceneName': 'Ending',
      });
      hub.emit('obsVendorEvent', {
        'eventType': 'StreamStateChanged',
        'outputActive': true,
      });
      await Future<void>.delayed(Duration.zero);

      expect(sceneEvents, hasLength(1));
      expect(
        triggerOf(
          'sceneChanged',
        ).matchesRuntime({'sceneName': 'Ending'}, sceneEvents.single),
        isTrue,
      );
      expect(
        triggerOf(
          'sceneChanged',
        ).matchesRuntime({'sceneName': 'Intro'}, sceneEvents.single),
        isFalse,
      );
      expect(streamEvents, hasLength(1));
      expect(
        triggerOf(
          'streamStateChanged',
        ).matchesRuntime({'outputActive': 'true'}, streamEvents.single),
        isTrue,
      );
      expect(
        triggerOf(
          'streamStateChanged',
        ).matchesRuntime({'outputActive': 'false'}, streamEvents.single),
        isFalse,
      );
    },
  );
}
