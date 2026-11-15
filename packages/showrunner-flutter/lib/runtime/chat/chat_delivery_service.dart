import 'dart:async';

import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/twitch/account_runtime.dart';
import 'package:showrunner_flutter/plugins/kick/contracts.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';
import 'package:showrunner_flutter/domain/chat/chat_message.dart';
import 'package:showrunner_flutter/domain/chat/chat_delivery.dart';

import 'package:showrunner_flutter/domain/chat/chat_action.dart';

final class ChatDeliveryService {
  ChatDeliveryService({
    required this.dataService,
    required this.registryFuture,
    required this.isClosed,
    required this.refreshIdentities,
    required this.liveChatId,
    required this.runConfiguredAction,
    required this.markDeleted,
  });
  final ShowRunnerDataService dataService;
  final Future<DartPluginRegistry> registryFuture;
  final bool Function() isClosed;
  final Future<void> Function() refreshIdentities;
  final String Function() liveChatId;
  final Future<void> Function(
    String id, {
    required ChatPlatform platform,
    required String input,
  })
  runConfiguredAction;
  final void Function(ChatPlatform platform, String id, {String? channelId})
  markDeleted;
  void validateSend(
    ChatPlatform platform,
    String message,
    ChatSendAccount account,
  ) {
    if (account == ChatSendAccount.bot && platform == ChatPlatform.youtube) {
      throw const FormatException(
        'A separate bot account is available for Twitch only.',
      );
    }
    if (message.isEmpty) throw const FormatException('Enter a chat message.');
    if (platform == ChatPlatform.kick) {
      validateKickMessage(message);
      return;
    }
    if (message.length > (platform == ChatPlatform.twitch ? 500 : 200)) {
      throw const FormatException('Message exceeds the platform limit.');
    }
  }

  Future<void> send(
    ChatPlatform platform,
    String text, {
    ChatSendAccount account = ChatSendAccount.broadcaster,
  }) async {
    if (isClosed()) throw StateError('Chat is closed.');
    final message = text.trim();
    if (message.startsWith('/action:')) {
      final token = message.split(RegExp(r'\s')).first;
      return runConfiguredAction(
        token.substring('/action:'.length),
        platform: platform,
        input: message.substring(token.length).trimLeft(),
      );
    }
    validateSend(platform, message, account);
    await refreshIdentities();
    final registry = await registryFuture;
    final twitch = platform == ChatPlatform.twitch
        ? await loadTwitchChannelSettings(dataService)
        : <String, dynamic>{};
    final config = platform == ChatPlatform.twitch
        ? {
            'broadcasterId': twitch['broadcasterId'],
            // The configured registry authenticates using the channel account.
            'moderatorId': twitch['broadcasterId'],
            'account': account.name,
            'message': message,
          }
        : platform == ChatPlatform.kick
        ? {
            'account': account == ChatSendAccount.bot ? 'bot' : 'user',
            'message': message,
          }
        : {'liveChatId': liveChatId(), 'message': message};
    if (platform == ChatPlatform.youtube && liveChatId().isEmpty) {
      throw StateError('Connect a YouTube live chat first.');
    }
    if (isClosed()) throw StateError('Chat is closed.');
    // Never echo locally: provider delivery owns history, avoiding duplicates and false success.
    await registry.invokeActionKey(
      ActionKey(
        plugin: PluginId(platform.name),
        action: ActionId(
          platform == ChatPlatform.twitch ? 'chat' : 'sendChatMessage',
        ),
      ),
      config,
    );
  }

  List<ChatQuickAction> quickActionsFor(ChatMessage message) => [
    if (!message.deleted && message.id.isNotEmpty) ...[
      ChatQuickAction.deleteMessage,
      if (message.platform == ChatPlatform.twitch) ...[
        ChatQuickAction.pinMessage,
        ChatQuickAction.unpinMessage,
      ],
    ],
    if (!message.isBroadcaster && message.userId.isNotEmpty) ...[
      ChatQuickAction.timeout,
      ChatQuickAction.ban,
      if (message.platform == ChatPlatform.twitch) ...[
        ChatQuickAction.unban,
        ChatQuickAction.warnUser,
        message.isVip ? ChatQuickAction.removeVip : ChatQuickAction.addVip,
        message.isModerator
            ? ChatQuickAction.removeModerator
            : ChatQuickAction.addModerator,
      ],
      if (message.platform == ChatPlatform.kick) ChatQuickAction.unban,
    ],
  ];

  Future<void> quickAction(
    ChatMessage message,
    ChatQuickAction action, {
    String reason = '',
  }) async {
    if (isClosed()) throw StateError('Chat is closed.');
    final messageAction = {
      ChatQuickAction.deleteMessage,
      ChatQuickAction.pinMessage,
      ChatQuickAction.unpinMessage,
    }.contains(action);
    if (!messageAction && message.userId.isEmpty) {
      throw StateError('This message has no provider user ID.');
    }
    if (messageAction && message.id.isEmpty) {
      throw StateError('This message has no provider message ID.');
    }
    if (message.isBroadcaster && !messageAction) {
      throw StateError('The channel owner cannot be banned or timed out.');
    }
    final registry = await registryFuture;
    final settings = message.platform == ChatPlatform.twitch
        ? await loadTwitchChannelSettings(dataService)
        : <String, dynamic>{};
    final actionId = message.platform == ChatPlatform.twitch
        ? switch (action) {
            ChatQuickAction.deleteMessage => 'deleteMessage',
            ChatQuickAction.timeout => 'timeout',
            ChatQuickAction.ban => 'ban',
            ChatQuickAction.unban => 'unban',
            ChatQuickAction.pinMessage => 'pinMessage',
            ChatQuickAction.unpinMessage => 'unpinMessage',
            ChatQuickAction.warnUser => 'warnUser',
            ChatQuickAction.addVip => 'addVip',
            ChatQuickAction.removeVip => 'removeVip',
            ChatQuickAction.addModerator => 'addModerator',
            ChatQuickAction.removeModerator => 'removeModerator',
          }
        : message.platform == ChatPlatform.kick
        ? switch (action) {
            ChatQuickAction.deleteMessage => 'deleteMessage',
            ChatQuickAction.timeout => 'timeoutUser',
            ChatQuickAction.ban => 'banUser',
            ChatQuickAction.unban => 'unbanUser',
            _ => throw StateError('This action is unavailable for Kick.'),
          }
        : switch (action) {
            ChatQuickAction.deleteMessage => 'deleteMessage',
            ChatQuickAction.timeout || ChatQuickAction.ban => 'banUser',
            ChatQuickAction.unban => throw StateError(
              'YouTube unban requires the ban ID, available in the YouTube workspace.',
            ),
            _ => throw StateError(
              'This quick action is available for Twitch only.',
            ),
          };
    if (isClosed()) throw StateError('Chat is closed.');
    await registry.invokeActionKey(
      ActionKey(
        plugin: PluginId(message.platform.name),
        action: ActionId(actionId),
      ),
      {
        'broadcasterId': message.channelId.isNotEmpty
            ? message.channelId
            : settings['broadcasterId'],
        'moderatorId': settings['broadcasterId'],
        'messageId': message.id,
        'viewerId': message.userId,
        if (message.platform == ChatPlatform.kick) 'userId': message.userId,
        'channelId': message.userId,
        'liveChatId': message.channelId.isNotEmpty
            ? message.channelId
            : liveChatId(),
        if (action == ChatQuickAction.timeout) 'duration': 60,
        if (message.platform == ChatPlatform.kick &&
            action == ChatQuickAction.timeout)
          'durationMinutes': 1,
        'banDurationSeconds': action == ChatQuickAction.timeout ? 60 : 0,
        'reason': reason,
      },
    );
    if (action == ChatQuickAction.deleteMessage) {
      markDeleted(message.platform, message.id, channelId: message.channelId);
    }
  }
}
