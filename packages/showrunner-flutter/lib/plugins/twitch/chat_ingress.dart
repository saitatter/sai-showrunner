import 'package:showrunner_flutter/plugins/twitch/chat_message.dart';
import 'dart:async';
import '../../domain/chat/message.dart';
import '../../runtime/chat/ingress.dart';

List<StreamSubscription<Map<String, dynamic>>> subscribeTwitchChat(
  ChatIngressSink sink,
) {
  final eventHub = sink.eventHub;
  final subscriptions = <StreamSubscription<Map<String, dynamic>>>[];
  for (final type in [
    'follow',
    'subscription',
    'giftedSub',
    'redemption',
    'bits',
    'raid',
    'watchstreak',
    'ban',
    'timeout',
  ]) {
    subscriptions.add(
      eventHub
          .stream(type)
          .listen(
            (values) =>
                sink.addProviderFeedEvent(ChatPlatform.twitch, type, values),
          ),
    );
  }
  subscriptions.add(
    eventHub.stream('chat').listen((event) {
      final message = parseTwitchChatMessage(
        event,
        botIds: sink.botIdentities(ChatPlatform.twitch),
      );
      if (message != null) sink.ingest(message);
    }),
  );
  subscriptions.add(
    eventHub.stream('twitchWhisper').listen((event) {
      final whisper = event['whisper'];
      final text = whisper is Map ? whisper['text'] : null;
      if (text is! String || text.isEmpty) return;
      final message = parseTwitchChatMessage(
        {
          ...event,
          'message': text,
          'message_id': event['whisper_id'],
          'chatter_user_id': event['from_user_id'],
          'chatter_user_name': event['from_user_name'],
          'broadcaster_user_id':
              sink.channelIdentity(ChatPlatform.twitch).isEmpty
              ? event['to_user_id']
              : sink.channelIdentity(ChatPlatform.twitch),
        },
        origin:
            sink
                .botIdentities(ChatPlatform.twitch)
                .contains(event['to_user_id'])
            ? ChatOrigin.botWhisper
            : ChatOrigin.whisper,
        botIds: sink.botIdentities(ChatPlatform.twitch),
      );
      if (message != null) sink.ingest(message);
    }),
  );
  subscriptions.add(
    eventHub
        .stream('twitchChatDeleted')
        .listen(
          (event) => sink.markDeleted(
            ChatPlatform.twitch,
            '${event['message_id'] ?? ''}',
            channelId: event['broadcaster_user_id']?.toString(),
          ),
        ),
  );
  subscriptions.add(
    eventHub
        .stream('twitchChatCleared')
        .listen(
          (event) => sink.markUserDeleted(
            ChatPlatform.twitch,
            channelId: event['broadcaster_user_id']?.toString(),
            before: DateTime.tryParse('${event['providerTime'] ?? ''}'),
          ),
        ),
  );
  subscriptions.add(
    eventHub.stream('twitchUserChatCleared').listen((event) {
      final id = event['target_user_id'];
      if (id is String && id.isNotEmpty) {
        sink.markUserDeleted(
          ChatPlatform.twitch,
          channelId: event['broadcaster_user_id']?.toString(),
          userId: id,
          before: DateTime.tryParse('${event['providerTime'] ?? ''}'),
        );
      }
    }),
  );
  return subscriptions;
}
