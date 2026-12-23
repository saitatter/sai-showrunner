import 'dart:async';
import '../../domain/chat/message.dart';
import '../../runtime/chat/ingress.dart';
import 'chat_message.dart';

List<StreamSubscription<Map<String, dynamic>>> subscribeKickChat(
  ChatIngressSink sink,
) {
  final eventHub = sink.eventHub;
  final subscriptions = <StreamSubscription<Map<String, dynamic>>>[];
  for (final type in [
    'kickUserBanned',
    'kickUserTimedOut',
    'kickChannelFollowed',
    'kickChannelSubscribed',
    'kickChannelGiftedSub',
  ]) {
    subscriptions.add(
      eventHub
          .stream(type)
          .listen(
            (values) =>
                sink.addProviderFeedEvent(ChatPlatform.kick, type, values),
          ),
    );
  }
  subscriptions.add(
    eventHub.stream('kickChatMessage').listen((event) {
      final message = kickChatMessage(event);
      if (message != null) sink.ingest(message);
    }),
  );
  for (final eventId in ['kickUserBanned', 'kickUserTimedOut']) {
    subscriptions.add(
      eventHub.stream(eventId).listen((event) {
        sink.markUserDeleted(
          ChatPlatform.kick,
          userId: event['viewerId'] as String?,
          channelId: event['broadcasterId'] as String?,
          before: DateTime.tryParse(event['createdAt'] as String? ?? ''),
        );
      }),
    );
  }
  return subscriptions;
}
