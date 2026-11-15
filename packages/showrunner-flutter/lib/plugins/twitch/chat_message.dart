import '../../domain/chat/chat_message.dart';
import '../../runtime/expression.dart';

ChatMessage? parseTwitchChatMessage(
  RuntimeMap event, {
  DateTime? now,
  Set<String> botIds = const {},
  ChatOrigin? origin,
}) {
  final message = event['message'];
  final text = message is Map ? message['text'] : message;
  if (text is! String || text.isEmpty) return null;
  final userId = (event['chatter_user_id'] ?? event['viewerId'] ?? '')
      .toString();
  final channelId =
      (event['broadcaster_user_id'] ?? event['broadcasterId'] ?? '').toString();
  final badges = event['badges'];
  final names = badges is List
      ? badges.whereType<Map>().map((b) => b['set_id']?.toString()).toSet()
      : (badges?.toString() ?? '').split(',').toSet();
  return ChatMessage(
    platform: ChatPlatform.twitch,
    origin:
        origin ??
        (event['source_broadcaster_user_id'] != null &&
                event['source_broadcaster_user_id'] != channelId
            ? ChatOrigin.sharedChat
            : ['sub', 'resub'].contains(event['notice_type'])
            ? ChatOrigin.subscription
            : ChatOrigin.chat),
    id: (event['message_id'] ?? event['messageId'] ?? '').toString(),
    channelId: channelId,
    userId: userId,
    userName: (event['chatter_user_name'] ?? event['viewerName'] ?? userId)
        .toString(),
    text: text,
    receivedAt: now ?? DateTime.now(),
    isModerator: names.contains('moderator'),
    isSubscriber: names.contains('subscriber') || names.contains('founder'),
    isVip: names.contains('vip'),
    isBroadcaster:
        names.contains('broadcaster') ||
        (channelId.isNotEmpty && channelId == userId),
    isBot: botIds.contains(userId),
    source: event,
  );
}
