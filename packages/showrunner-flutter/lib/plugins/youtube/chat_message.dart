import '../../domain/chat/chat_message.dart';
import '../../runtime/expression.dart';

ChatMessage? parseYouTubeChatMessage(
  RuntimeMap event, {
  DateTime? now,
  Set<String> botIds = const {},
  String liveChatId = '',
}) {
  final snippet = event['snippet'];
  final author = event['authorDetails'];
  if (snippet is! Map || author is! Map) return null;
  final type = snippet['type'];
  if (type != null &&
      type != 'textMessageEvent' &&
      type != 'superChatEvent' &&
      type != 'superStickerEvent') {
    return null;
  }
  final text = snippet['displayMessage'];
  if (text is! String || text.isEmpty) return null;
  final userId = (author['channelId'] ?? snippet['authorChannelId'] ?? '')
      .toString();
  return ChatMessage(
    platform: ChatPlatform.youtube,
    id: (event['id'] ?? '').toString(),
    channelId: (snippet['liveChatId'] ?? liveChatId).toString(),
    userId: userId,
    userName: (author['displayName'] ?? userId).toString(),
    text: text,
    receivedAt: now ?? DateTime.now(),
    isModerator: author['isChatModerator'] == true,
    isSubscriber: author['isChatSponsor'] == true,
    isBroadcaster: author['isChatOwner'] == true,
    isBot: botIds.contains(userId),
    source: event,
  );
}
