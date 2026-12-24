import 'package:showrunner_flutter/runtime/expression.dart';

enum ChatPlatform { twitch, youtube, kick }

enum ChatOrigin {
  chat,
  sharedChat,
  whisper,
  botWhisper,
  subscription,
  internal,
}

enum ChatPermission { everyone, subscriber, vip, moderator, broadcaster }

final class ChatMessage {
  ChatMessage({
    required this.platform,
    required this.id,
    required this.channelId,
    required this.userId,
    required this.userName,
    required this.text,
    required this.receivedAt,
    this.origin = ChatOrigin.chat,
    this.isModerator = false,
    this.isSubscriber = false,
    this.isVip = false,
    this.isBroadcaster = false,
    this.isBot = false,
    this.deleted = false,
    Map<String, dynamic> source = const {},
  }) : source = Map.unmodifiable(source);

  final ChatPlatform platform;
  final ChatOrigin origin;
  final String id;
  final String channelId;
  final String userId;
  final String userName;
  final String text;
  final DateTime receivedAt;
  final bool isModerator, isSubscriber, isVip, isBroadcaster, isBot, deleted;
  final Map<String, dynamic> source;

  late final String identity =
      '${platform.name}:$channelId:${id.isNotEmpty ? id : 'missing:${receivedAt.microsecondsSinceEpoch}:$userId:${text.hashCode}'}';
  DateTime? get publishedAt {
    final snippet = source['snippet'];
    final value =
        source['providerTime'] ??
        (snippet is Map ? snippet['publishedAt'] : null);
    return value is String ? DateTime.tryParse(value) : null;
  }

  String get userIdentity => '${platform.name}:$userId';

  bool permits(ChatPermission permission) => switch (permission) {
    ChatPermission.everyone => true,
    ChatPermission.broadcaster => isBroadcaster,
    ChatPermission.moderator => isBroadcaster || isModerator,
    ChatPermission.subscriber => isBroadcaster || isModerator || isSubscriber,
    ChatPermission.vip => isBroadcaster || isModerator || isVip,
  };

  bool hasRole(ChatPermission role) => switch (role) {
    ChatPermission.everyone => true,
    ChatPermission.broadcaster => isBroadcaster,
    ChatPermission.moderator => isModerator,
    ChatPermission.subscriber => isSubscriber,
    ChatPermission.vip => isVip,
  };

  RuntimeMap get context => {
    'platform': platform.name,
    'origin': origin.name,
    'viewerId': userId,
    'viewerName': userName,
    'messageId': id,
    'message': text,
    'channelId': channelId,
    if (platform == ChatPlatform.youtube) 'liveChatId': channelId,
    if (platform != ChatPlatform.youtube) 'broadcasterId': channelId,
    'isModerator': isModerator,
    'isMember': isSubscriber,
    'isOwner': isBroadcaster,
  };

  ChatMessage markDeleted() => ChatMessage(
    platform: platform,
    id: id,
    channelId: channelId,
    userId: userId,
    userName: userName,
    text: text,
    receivedAt: receivedAt,
    origin: origin,
    isModerator: isModerator,
    isSubscriber: isSubscriber,
    isVip: isVip,
    isBroadcaster: isBroadcaster,
    isBot: isBot,
    deleted: true,
    source: source,
  );
}
