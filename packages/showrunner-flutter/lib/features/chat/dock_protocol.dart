import 'package:showrunner_flutter/domain/chat/action.dart';
import 'package:showrunner_flutter/domain/chat/message.dart';
import 'package:showrunner_flutter/runtime/chat/unified_chat_runtime.dart';
import 'package:showrunner_flutter/domain/chat/preferences.dart';
import 'package:showrunner_flutter/domain/chat/delivery.dart';

final class ChatDockProtocolException implements Exception {
  const ChatDockProtocolException(this.code, [this.status = 400]);
  final String code;
  final int status;
}

sealed class ChatDockRequest {
  const ChatDockRequest();
  Future<void> execute(UnifiedChatRuntime runtime);

  static ChatDockRequest parse(String path, Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const ChatDockProtocolException('invalid_payload');
    }
    final allowed = switch (path) {
      '/api/send' => {'platform', 'message', 'account'},
      '/api/send-many' => {'targets', 'message'},
      '/api/profile' => {'identity'},
      '/api/configured-action' => {'id', 'platform', 'identity', 'eventId'},
      '/api/action' => {'identity', 'action', 'reason'},
      '/api/clear' => <String>{},
      '/api/preferences' => null,
      _ => throw const ChatDockProtocolException('not_found', 404),
    };
    if (allowed != null && value.keys.any((key) => !allowed.contains(key))) {
      throw const ChatDockProtocolException('invalid_payload');
    }
    String text(String key, [int max = 512]) {
      final field = value[key];
      if (field is! String || field.trim().isEmpty || field.length > max) {
        throw const ChatDockProtocolException('invalid_payload');
      }
      return field;
    }

    String? optional(String key) => value[key] == null ? null : text(key);
    ChatPlatform platform() {
      final name = text('platform', 16);
      return ChatPlatform.values
              .where((entry) => entry.name == name)
              .firstOrNull ??
          (throw const ChatDockProtocolException('invalid_platform'));
    }

    ChatSendAccount account(Object? name) => switch (name) {
      null || 'broadcaster' => ChatSendAccount.broadcaster,
      'bot' => ChatSendAccount.bot,
      _ => throw const ChatDockProtocolException('invalid_account'),
    };

    switch (path) {
      case '/api/profile':
        return ChatDockProfile(text('identity'));
      case '/api/send':
        final target = platform();
        final message = text(
          'message',
          target == ChatPlatform.kick
              ? 2048
              : target == ChatPlatform.twitch
              ? 500
              : 200,
        );
        return ChatDockSend(target, message, account(value['account']));
      case '/api/send-many':
        final raw = value['targets'];
        if (raw is! Map<String, dynamic> ||
            raw.isEmpty ||
            raw.length > ChatPlatform.values.length) {
          throw const ChatDockProtocolException('invalid_targets');
        }
        final targets = <ChatPlatform, ChatSendAccount>{};
        for (final entry in raw.entries) {
          final target = ChatPlatform.values
              .where((p) => p.name == entry.key)
              .firstOrNull;
          if (target == null) {
            throw const ChatDockProtocolException('invalid_platform');
          }
          targets[target] = account(entry.value);
        }
        return ChatDockSendMany(
          Map.unmodifiable(targets),
          text('message', 2048),
        );
      case '/api/configured-action':
        return ChatDockConfiguredAction(
          text('id', 128),
          platform(),
          optional('identity'),
          optional('eventId'),
        );
      case '/api/action':
        final name = text('action', 32);
        final action = ChatQuickAction.values
            .where((entry) => entry.name == name)
            .firstOrNull;
        if (action == null) {
          throw const ChatDockProtocolException('invalid_action');
        }
        final reason = optional('reason') ?? '';
        if (reason.length > 500 ||
            (action == ChatQuickAction.warnUser && reason.trim().isEmpty)) {
          throw const ChatDockProtocolException('invalid_reason');
        }
        return ChatDockAction(text('identity'), action, reason: reason);
      case '/api/clear':
        return const ChatDockClear();
      case '/api/preferences':
        if (value['version'] != 1) {
          throw const ChatDockProtocolException('unsupported_preferences');
        }
        try {
          final fields = ChatPreferences().toJson();
          if (value.keys.any((key) => !fields.containsKey(key))) {
            throw const ChatDockProtocolException('invalid_preferences');
          }
          return ChatDockPreferences(ChatPreferences.fromJson(value));
        } on Object {
          throw const ChatDockProtocolException('invalid_preferences');
        }
      default:
        throw const ChatDockProtocolException('not_found', 404);
    }
  }
}

final class ChatDockSend extends ChatDockRequest {
  const ChatDockSend(this.platform, this.message, this.account);
  final ChatPlatform platform;
  final String message;
  final ChatSendAccount account;
  @override
  Future<void> execute(UnifiedChatRuntime runtime) =>
      runtime.send(platform, message, account: account);
}

final class ChatDockSendMany extends ChatDockRequest {
  const ChatDockSendMany(this.targets, this.message);
  final Map<ChatPlatform, ChatSendAccount> targets;
  final String message;
  @override
  Future<ChatDeliveryResult> execute(UnifiedChatRuntime runtime) =>
      runtime.sendMany(targets, message);
}

final class ChatDockProfile extends ChatDockRequest {
  const ChatDockProfile(this.identity);
  final String identity;
  @override
  Future<Map<String, Object?>> execute(UnifiedChatRuntime runtime) async {
    final message = runtime.messages
        .where((m) => m.identity == identity)
        .firstOrNull;
    if (message == null) {
      throw const ChatDockProtocolException('target_not_found', 404);
    }
    await runtime.loadUserProfiles([message]);
    return {
      'profile': runtime.userProfile(message).toJson(),
      'status': runtime.profileStatus,
    };
  }
}

final class ChatDockConfiguredAction extends ChatDockRequest {
  const ChatDockConfiguredAction(
    this.id,
    this.platform,
    this.identity,
    this.eventId,
  );
  final String id;
  final ChatPlatform platform;
  final String? identity, eventId;
  @override
  Future<void> execute(UnifiedChatRuntime runtime) =>
      runtime.runConfiguredAction(
        id,
        platform: platform,
        messageIdentity: identity,
        eventId: eventId,
      );
}

final class ChatDockAction extends ChatDockRequest {
  const ChatDockAction(this.identity, this.action, {this.reason = ''});
  final String identity;
  final ChatQuickAction action;
  final String reason;
  @override
  Future<void> execute(UnifiedChatRuntime runtime) async {
    final target = runtime.messages
        .where((message) => message.identity == identity)
        .firstOrNull;
    if (target == null) {
      throw const ChatDockProtocolException('target_not_found', 404);
    }
    await runtime.quickAction(target, action, reason: reason);
  }
}

final class ChatDockClear extends ChatDockRequest {
  const ChatDockClear();
  @override
  Future<void> execute(UnifiedChatRuntime runtime) async {
    runtime.clearHistory();
  }
}

final class ChatDockPreferences extends ChatDockRequest {
  const ChatDockPreferences(this.preferences);
  final ChatPreferences preferences;
  @override
  Future<void> execute(UnifiedChatRuntime runtime) =>
      runtime.savePreferences(preferences);
}

/// Public chat projection; provider source payloads stay inside the runtime.
/// The catalog of completions and emotes is large and rarely changes.
Map<String, dynamic> chatDockSnapshot(
  UnifiedChatRuntime runtime, {
  bool includeCatalog = true,
}) => {
  'preferences': runtime.preferences.toJson(),
  'events': runtime.events.map((e) => e.context).toList(),
  'actions': [
    for (final action in runtime.configuredActions)
      if (action.enabled)
        {
          'id': action.id,
          'label': action.label,
          'scope': action.scope.name,
          'platforms': action.platforms.map((p) => p.name).toList(),
          'icon': action.icon,
          'color': action.color,
        },
  ],
  'messages': runtime.messages
      .where(
        (message) =>
            message.origin != ChatOrigin.whisper &&
            message.origin != ChatOrigin.botWhisper,
      )
      .map(
        (m) => {
          'identity': m.identity,
          ...m.context,
          'deleted': m.deleted,
          'profile': runtime.userProfile(m).toJson(),
          'quickActions': [
            for (final action in runtime.quickActionsFor(m))
              {'id': action.name, 'label': action.label},
          ],
          'parts': runtime
              .messageParts(m)
              .map(
                (part) =>
                    part.toJson(animate: runtime.preferences.animatedEmotes),
              )
              .toList(),
          'highlighted': runtime.preferences.highlights(m),
          'time': m.receivedAt.toUtc().toIso8601String(),
        },
      )
      .toList(),
  if (includeCatalog) ...{
    'completions': {
      for (final platform in ChatPlatform.values)
        platform.name: runtime
            .composerCompletions(platform)
            .map((s) => s.toJson())
            .toList(),
    },
    'emotes': runtime.emotes
        .map((e) => e.toJson(animate: runtime.preferences.animatedEmotes))
        .toList(),
  },
};
