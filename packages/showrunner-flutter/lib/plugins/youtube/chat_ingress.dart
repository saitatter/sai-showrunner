import 'package:showrunner_flutter/plugins/youtube/chat_message.dart';
import 'dart:async';
import '../../domain/chat/message.dart';
import '../../runtime/chat/ingress.dart';

List<StreamSubscription<Map<String, dynamic>>> subscribeYoutubeChat(
  ChatIngressSink sink,
) {
  final eventHub = sink.eventHub;
  final subscriptions = <StreamSubscription<Map<String, dynamic>>>[];
  for (final type in ['membership', 'superChat', 'superSticker']) {
    subscriptions.add(
      eventHub
          .stream(type)
          .listen(
            (values) =>
                sink.addProviderFeedEvent(ChatPlatform.youtube, type, values),
          ),
    );
  }
  for (final eventId in [
    'chatMessage',
    'superChat',
    'superSticker',
    'youtubeMessageDeleted',
    'youtubeUserBanned',
  ]) {
    subscriptions.add(
      eventHub.stream(eventId).listen((event) {
        final snippet = event['snippet'];
        if (snippet is Map && snippet['type'] == 'tombstone') {
          sink.markDeleted(
            ChatPlatform.youtube,
            '${event['id'] ?? ''}',
            channelId:
                snippet['liveChatId']?.toString() ??
                sink.channelIdentity(ChatPlatform.youtube),
          );
          return;
        }
        if (snippet is Map && snippet['type'] == 'userBannedEvent') {
          final details = snippet['userBannedDetails'];
          final banned = details is Map ? details['bannedUserDetails'] : null;
          final id = banned is Map ? banned['channelId'] : null;
          if (id is String && id.isNotEmpty) {
            sink.markUserDeleted(
              ChatPlatform.youtube,
              channelId:
                  snippet['liveChatId']?.toString() ??
                  sink.channelIdentity(ChatPlatform.youtube),
              userId: id,
              before: DateTime.tryParse('${snippet['publishedAt'] ?? ''}'),
            );
          }
          return;
        }
        if (snippet is Map && snippet['type'] == 'messageDeletedEvent') {
          final details = snippet['messageDeletedDetails'];
          if (details is Map) {
            sink.markDeleted(
              ChatPlatform.youtube,
              details['deletedMessageId']?.toString() ?? '',
              channelId:
                  snippet['liveChatId']?.toString() ??
                  sink.channelIdentity(ChatPlatform.youtube),
            );
          }
          return;
        }
        final message = parseYouTubeChatMessage(
          event,
          botIds: sink.botIdentities(ChatPlatform.youtube),
          liveChatId: sink.channelIdentity(ChatPlatform.youtube),
        );
        if (message != null) sink.ingest(message);
      }),
    );
  }
  return subscriptions;
}
