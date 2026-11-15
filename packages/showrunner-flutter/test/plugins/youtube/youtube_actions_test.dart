import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/youtube/actions.dart';
import 'package:showrunner_flutter/plugins/youtube/contracts.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  test('invalid timeout inputs cannot dispatch permanent bans', () async {
    final calls = <Map>[];
    final registry = DartPluginRegistry()
      ..register(
        createYouTubePlugin(
          YouTubeTransport((method, path, query, body) async {
            calls.add(body as Map);
            return {};
          }),
        ),
      );
    addTearDown(registry.close);
    Future<Object?> ban(Object? duration) => registry.invokeActionKey(
      ActionKey(plugin: PluginId('youtube'), action: ActionId('banUser')),
      {
        'channelId': 'fixture-user',
        'liveChatId': 'fixture-chat',
        if (duration != null) 'banDurationSeconds': duration,
      },
    );
    for (final invalid in ['60', true, -1, 0.5, double.nan, double.infinity]) {
      await expectLater(ban(invalid), throwsArgumentError);
    }
    expect(calls, isEmpty);
    await ban(60.0);
    expect((calls.last['snippet'] as Map)['type'], 'temporary');
    expect((calls.last['snippet'] as Map)['banDurationSeconds'], 60);
    await ban(0);
    expect((calls.last['snippet'] as Map)['type'], 'permanent');
    await ban(null);
    expect((calls.last['snippet'] as Map)['type'], 'permanent');
  });
  test('decodes action and event payloads into typed contracts', () async {
    final eventHub = DartPluginEventHub();
    final plugin = createYouTubePlugin(
      YouTubeTransport((method, path, query, body) async => const {}),
      eventHub: eventHub,
    );

    final message = plugin.actions
        .firstWhere((action) => action.actionId.value == 'sendChatMessage')
        .decodeConfig({'message': 'hello'});
    expect(message, isA<YouTubeSendChatMessageConfig>());
    expect((message as YouTubeSendChatMessageConfig).message, 'hello');

    final ban = plugin.actions
        .firstWhere((action) => action.actionId.value == 'banUser')
        .decodeConfig({'channelId': 'channel-1', 'banDurationSeconds': 30});
    expect(ban, isA<YouTubeBanUserConfig>());
    expect((ban as YouTubeBanUserConfig).durationSeconds, 30);

    final trigger = plugin.triggers.firstWhere(
      (item) => item.triggerId.value == 'chatMessage',
    );
    final expectation = expectLater(
      trigger.listenFromRuntime(),
      emits({
        'viewerId': 'viewer-1',
        'viewerName': 'Ada',
        'message': 'hello',
        'messageId': 'message-1',
        'avatarUrl': '',
        'isModerator': false,
        'isMember': true,
        'isOwner': false,
      }),
    );
    eventHub.emit('chatMessage', {
      'viewerId': 'viewer-1',
      'viewerName': 'Ada',
      'message': 'hello',
      'messageId': 'message-1',
      'isModerator': false,
      'isMember': true,
      'isOwner': false,
    });
    await expectation;
    await eventHub.dispose();
  });

  test(
    'builds authorized YouTube API actions through an injectable transport',
    () async {
      final requests = <String>[];
      final transport = YouTubeTransport((method, path, query, body) async {
        requests.add('$method $path ${query['id'] ?? query['part']}');
        return {};
      });
      final registry = DartPluginRegistry()
        ..register(createYouTubePlugin(transport));

      await registry.invokeAction('youtube', 'sendChatMessage', {
        'message': 'hello',
      }, context: EvaluationContext(contextState: {'liveChatId': 'chat-1'}));
      await registry.invokeAction('youtube', 'banUser', {
        'channelId': 'channel-1',
        'banDurationSeconds': 30,
      }, context: EvaluationContext(contextState: {'liveChatId': 'chat-1'}));

      expect(requests, [
        'POST /youtube/v3/liveChat/messages snippet',
        'POST /youtube/v3/liveChat/bans snippet',
      ]);
    },
  );

  test('declares editor schemas for every YouTube action', () {
    final plugin = createYouTubePlugin(
      YouTubeTransport((method, path, query, body) async => const {}),
    );

    expect(plugin.actions, isNotEmpty);
    expect(
      plugin.actions.every((action) => action.configSchema != null),
      isTrue,
    );
  });
}
