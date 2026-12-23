import '../../runtime/expression.dart';

RuntimeMap flattenYouTubeEvent(Map<String, dynamic> item, {String? eventType}) {
  final snippet = item['snippet'] is Map
      ? Map<String, dynamic>.from(item['snippet'] as Map)
      : const <String, dynamic>{};
  final author = item['authorDetails'] is Map
      ? Map<String, dynamic>.from(item['authorDetails'] as Map)
      : const <String, dynamic>{};
  final superChat = snippet['superChatDetails'] is Map
      ? Map<String, dynamic>.from(snippet['superChatDetails'] as Map)
      : const <String, dynamic>{};
  final superSticker = snippet['superStickerDetails'] is Map
      ? Map<String, dynamic>.from(snippet['superStickerDetails'] as Map)
      : const <String, dynamic>{};
  RuntimeMap details(String key) => snippet[key] is Map
      ? Map<String, dynamic>.from(snippet[key] as Map)
      : const <String, dynamic>{};
  final membership = {
    ...details('newSponsorDetails'),
    ...details('memberMilestoneChatDetails'),
    ...details('giftMembershipReceivedDetails'),
  };
  final gifting = details('membershipGiftingDetails');
  final ban = details('userBannedDetails');
  final banned = ban['bannedUserDetails'] is Map
      ? Map<String, dynamic>.from(ban['bannedUserDetails'] as Map)
      : author;
  final levelName =
      membership['memberLevelName'] ?? gifting['giftMembershipsLevelName'];
  final textDetails = snippet['textMessageDetails'] is Map
      ? Map<String, dynamic>.from(snippet['textMessageDetails'] as Map)
      : const <String, dynamic>{};
  final message =
      textDetails['messageText'] ??
      superChat['userComment'] ??
      superSticker['userComment'] ??
      membership['userComment'] ??
      levelName ??
      '';
  final normalized = <String, dynamic>{
    'viewerId': banned['channelId'] ?? snippet['authorChannelId'] ?? '',
    'viewerName': banned['displayName'] ?? '',
    'message': message,
    'messageId': item['id'] ?? '',
    'avatarUrl': banned['profileImageUrl'] ?? '',
    'isModerator': author['isChatModerator'] == true,
    'isMember': author['isChatSponsor'] == true,
    'isOwner': author['isChatOwner'] == true,
  };
  void addIfPresent(String key, dynamic value) {
    if (value != null) normalized[key] = value;
  }

  addIfPresent('amountMicros', superChat['amountMicros']);
  addIfPresent('currency', superChat['currency']);
  addIfPresent('amountMicros', superSticker['amountMicros']);
  addIfPresent('currency', superSticker['currency']);
  addIfPresent('eventType', eventType);
  addIfPresent('memberLevelName', levelName);
  addIfPresent('giftCount', gifting['giftMembershipsCount']);
  addIfPresent('gifterId', membership['gifterChannelId']);
  addIfPresent('banType', ban['banType']);
  addIfPresent(
    'banDurationSeconds',
    num.tryParse('${ban['banDurationSeconds']}'),
  );
  addIfPresent('memberMonth', membership['memberMonth']);

  return {...item, ...normalized};
}

/// Null marks provider bookkeeping that has no trigger, such as polls and
/// members-only mode changes. It must not surface as an empty chat message.
String? youTubeDomainEventType(String? type) {
  return switch (type) {
    'textMessageEvent' => 'chatMessage',
    'superChatEvent' => 'superChat',
    'superStickerEvent' => 'superSticker',
    'memberMilestoneChatEvent' ||
    'newSponsorEvent' ||
    'membershipGiftingEvent' ||
    'giftMembershipReceivedEvent' => 'membership',
    'tombstone' => 'youtubeMessageDeleted',
    'userBannedEvent' => 'youtubeUserBanned',
    _ => null,
  };
}
