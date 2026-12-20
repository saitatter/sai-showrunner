import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/kick/actions.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/youtube/actions.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  test(
    'YouTube timeoutUser, updateBroadcast, transitionBroadcast and triggers work',
    () async {
      final calls = <(String, String, RuntimeMap, Object?)>[];
      final hub = DartPluginEventHub();
      addTearDown(hub.dispose);
      final manifest = createYouTubePlugin(
        YouTubeTransport((method, path, query, body) async {
          calls.add((method, path, query, body));
          return {'ok': true};
        }),
        eventHub: hub,
      );
      final registry = DartPluginRegistry()..register(manifest);
      await registry.start();
      addTearDown(registry.close);

      await registry.invokeAction('youtube', 'timeoutUser', {
        'liveChatId': 'lc-1',
        'channelId': 'uc-9',
        'durationSeconds': 120,
      }, context: EvaluationContext());
      expect(
        () => registry.invokeAction('youtube', 'timeoutUser', {
          'liveChatId': 'lc-1',
          'channelId': 'uc-9',
          'durationSeconds': 0,
        }, context: EvaluationContext()),
        throwsArgumentError,
      );
      await registry.invokeAction('youtube', 'updateBroadcast', {
        'broadcastId': 'b-1',
        'title': 'Live Dev',
        'description': 'Coding',
      }, context: EvaluationContext());
      await registry.invokeAction('youtube', 'transitionBroadcast', {
        'broadcastId': 'b-1',
        'broadcastStatus': 'live',
      }, context: EvaluationContext());

      expect(calls.map((c) => '${c.$1} ${c.$2}').toList(), [
        'POST /youtube/v3/liveChat/bans',
        'PUT /youtube/v3/liveBroadcasts',
        'POST /youtube/v3/liveBroadcasts/transition',
      ]);

      final deleted = <RuntimeMap>[];
      final sub = manifest.triggers
          .firstWhere((t) => t.triggerId == const TriggerId('messageDeleted'))
          .listenFromRuntime()
          .listen(deleted.add);
      addTearDown(sub.cancel);
      hub.emit('youtubeMessageDeleted', {'messageId': 'm-1'});
      await Future<void>.delayed(Duration.zero);
      expect(deleted.single['messageId'], 'm-1');
    },
  );

  test('Kick updateChannel and new event triggers work', () async {
    final calls = <(String, String, Object?)>[];
    final hub = DartPluginEventHub();
    addTearDown(hub.dispose);
    final manifest = createKickPlugin(
      KickTransport((method, path, query, body) async {
        calls.add((method, path, body));
        return {'ok': true};
      }),
      eventHub: hub,
    );
    final registry = DartPluginRegistry()..register(manifest);
    await registry.start();
    addTearDown(registry.close);

    await registry.invokeAction('kick', 'updateChannel', {
      'streamTitle': 'ShowRunner Stream',
      'categoryId': 15,
    }, context: EvaluationContext());
    expect(calls.single.$1, 'PATCH');
    expect(calls.single.$2, '/public/v1/channels');
    expect(calls.single.$3, {
      'stream_title': 'ShowRunner Stream',
      'category_id': 15,
    });

    final follows = <RuntimeMap>[];
    final sub = manifest.triggers
        .firstWhere((t) => t.triggerId == const TriggerId('channelFollowed'))
        .listenFromRuntime()
        .listen(follows.add);
    addTearDown(sub.cancel);
    hub.emit('kickChannelFollowed', {'viewerId': '42', 'viewerName': 'Alice'});
    await Future<void>.delayed(Duration.zero);
    expect(follows.single['viewerName'], 'Alice');
  });
}
