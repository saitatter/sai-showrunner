import 'ingress.dart';
import '../../plugins/twitch/chat_ingress.dart';
import '../../plugins/youtube/chat_ingress.dart';
import '../../plugins/kick/chat_ingress.dart';
import 'profile_service.dart';
import 'delivery_service.dart';
import 'package:showrunner_flutter/domain/chat/action.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/twitch/account_runtime.dart';
import 'package:showrunner_flutter/plugins/twitch/chat_profiles.dart';
import 'package:showrunner_flutter/plugins/overlays/chat_projection.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';
import 'package:showrunner_flutter/services/data_service.dart';
import 'package:showrunner_flutter/services/http_provider_transports.dart';
import 'package:showrunner_flutter/domain/chat/message.dart';
import 'package:showrunner_flutter/domain/chat/delivery.dart';
import 'package:showrunner_flutter/domain/chat/user_profile.dart';
import 'package:showrunner_flutter/domain/chat/completion.dart';
import 'package:showrunner_flutter/domain/chat/preferences.dart';
import 'package:showrunner_flutter/domain/chat/configured_chat_action.dart';
import 'package:showrunner_flutter/runtime/chat/emote.dart';
import 'package:showrunner_flutter/runtime/chat/emote_catalog.dart';
import 'package:showrunner_flutter/runtime/chat/command_manager.dart';

final class UnifiedChatRuntime extends ChangeNotifier
    implements ChatIngressSink {
  UnifiedChatRuntime({
    required this.eventHub,
    required this.dataService,
    required this.registryFuture,
    required this.commands,
    this.youtubeLiveChatId,
    this.executeAction,
    ChatEmoteCatalog? emoteCatalog,
    TwitchChatMetadataSource? twitchProfiles,
    this.historyLimit = 500,
  }) : emoteCatalog = emoteCatalog ?? ChatEmoteCatalog(),
       twitchProfiles =
           twitchProfiles ??
           TwitchChatMetadataSource(dataService: dataService) {
    profiles = ChatProfileService(
      twitchProfiles: this.twitchProfiles,
      onChanged: () {
        if (!_closed) notifyListeners();
      },
    );
    delivery = ChatDeliveryService(
      dataService: dataService,
      registryFuture: registryFuture,
      isClosed: () => _closed,
      refreshIdentities: refreshIdentities,
      liveChatId: () => _liveChatId,
      runConfiguredAction: runConfiguredAction,
      markDeleted: markDeleted,
    );
  }

  final ChatEmoteCatalog emoteCatalog;
  final TwitchChatMetadataSource twitchProfiles;
  late final ChatProfileService profiles;
  String get profileStatus => profiles.profileStatus;
  Future<void> loadUserProfiles(Iterable<ChatMessage> messages) =>
      profiles.loadUserProfiles(messages);
  ChatUserProfile userProfile(ChatMessage message) =>
      profiles.userProfile(message);
  late final ChatDeliveryService delivery;

  @override
  final DartPluginEventHub eventHub;
  final DataService dataService;
  final Future<DartPluginRegistry> registryFuture;
  final ChatCommandManager commands;
  final String? Function()? youtubeLiveChatId;
  final int historyLimit;
  final Future<void> Function(ConfiguredChatAction, Map<String, dynamic>)?
  executeAction;
  List<ConfiguredChatAction> _configuredActions = const [];

  /// Read-only; every change replaces the list.
  List<ConfiguredChatAction> get configuredActions => _configuredActions;
  bool _actionsValid = true;
  final _events = <ChatFeedEvent>[];
  final _seenEvents = <String>{};
  int _eventSequence = 0;
  List<ChatFeedEvent> get events => List.unmodifiable(_events);

  Future<void> saveActions(List<ConfiguredChatAction> actions) async {
    if (!_actionsValid) {
      throw StateError('Existing chat actions are invalid and were preserved.');
    }
    if (actions.length > 100 ||
        actions.map((a) => a.id).toSet().length != actions.length) {
      throw const FormatException('Too many chat actions or duplicate IDs.');
    }
    final snapshot = List<ConfiguredChatAction>.unmodifiable(actions);
    await dataService.savePluginSettings('chat-actions', {
      'version': 1,
      'actions': snapshot.map((a) => a.toJson()).toList(),
    });
    _configuredActions = snapshot;
    if (!_closed) notifyListeners();
  }

  Iterable<ConfiguredChatAction> actionsFor(
    ChatActionScope scope,
    ChatPlatform platform,
  ) => _configuredActions.where(
    (a) => a.enabled && a.scope == scope && a.platforms.contains(platform),
  );

  Future<void> runConfiguredAction(
    String id, {
    required ChatPlatform platform,
    String? messageIdentity,
    String? eventId,
    String input = '',
  }) async {
    final action = _configuredActions
        .where((a) => a.id == id && a.enabled)
        .firstOrNull;
    if (action == null || !action.platforms.contains(platform)) {
      throw StateError('Chat action is unavailable.');
    }
    Map<String, dynamic> target = {'platform': platform.name};
    switch (action.scope) {
      case ChatActionScope.global:
        break;
      case ChatActionScope.message || ChatActionScope.user:
        final message = messages
            .where(
              (m) =>
                  m.identity == messageIdentity &&
                  m.platform == platform &&
                  !m.deleted,
            )
            .firstOrNull;
        if (message == null) {
          throw StateError('The target message is no longer available.');
        }
        target = message.context;
      case ChatActionScope.event:
        final event = _events
            .where((e) => e.id == eventId && e.platform == platform)
            .firstOrNull;
        if (event == null) {
          throw StateError('The target event is no longer available.');
        }
        target = event.context;
    }
    final execute = executeAction;
    if (execute == null) {
      throw StateError('Chat action execution is unavailable.');
    }
    await execute(action, {
      ...target,
      'chatActionId': id,
      'chatActionScope': action.scope.name,
      'actionArguments': action.arguments,
      'actionInput': input,
    });
  }

  @override
  void addProviderFeedEvent(
    ChatPlatform platform,
    String type,
    Map<String, dynamic> values,
  ) {
    String value(Object? text) =>
        text is String ? text.substring(0, text.length.clamp(0, 2000)) : '';
    final snippet = values['snippet'] is Map
        ? values['snippet'] as Map
        : const {};
    final author = values['authorDetails'] is Map
        ? values['authorDetails'] as Map
        : const {};
    final providerId = value(values['id']);
    final id =
        '${platform.name}:$type:${providerId.isEmpty ? ++_eventSequence : providerId}';
    if (!_seenEvents.add(id)) return;
    if (_seenEvents.length > 4096) _seenEvents.remove(_seenEvents.first);
    _events.add(
      ChatFeedEvent(
        id: id,
        platform: platform,
        type: type,
        time: DateTime.now(),
        userId: value(
          values['viewerId'] ?? values['user_id'] ?? author['channelId'],
        ),
        userName: value(
          values['viewerName'] ?? values['user_name'] ?? author['displayName'],
        ),
        message: value(
          values['message'] ??
              values['user_input'] ??
              snippet['displayMessage'],
        ),
      ),
    );
    while (_events.length > historyLimit) {
      _events.removeAt(0);
    }
    if (!_closed) notifyListeners();
  }

  final _subscriptions = <StreamSubscription<Map<String, dynamic>>>[];
  final _messages = <ChatMessage>[];
  final _seen = <String>{};
  final _deletedIds = <String>{};
  final _clearBefore = <String, DateTime>{};
  final _botIds = <ChatPlatform, Set<String>>{};
  String _liveChatId = '';
  String _twitchChannelId = '';
  bool _closed = false;
  Object? error;
  ChatPreferences preferences = ChatPreferences();
  bool _preferencesValid = true;
  int _changingPreferences = 0;
  final _hidden = <String>{};
  final _pending = <String>{};
  Future<void> _filterTail = Future.value();
  Future<void> get filtersSettled => _filterTail;
  ChatEmoteIndex _emotes = ChatEmoteIndex(const [
    ChatEmote(':smile:', '😀'),
    ChatEmote(':heart:', '❤️'),
    ChatEmote(':wave:', '👋'),
    ChatEmote(':party:', '🎉'),
  ]);

  /// Read-only; loading a catalog replaces the list.
  List<ChatEmote> get emotes => _emotes.catalog;
  List<ChatMessage> get messages => List.unmodifiable(
    _messages.where(
      (message) =>
          !_hidden.contains(message.identity) &&
          !_pending.contains(message.identity),
    ),
  );

  List<OverlayChatEntry> overlayChatHistory() {
    if (_closed) throw StateError('Chat is closed.');
    return [
      for (final message in messages)
        if (!message.deleted &&
            {
              ChatOrigin.chat,
              ChatOrigin.sharedChat,
              ChatOrigin.subscription,
            }.contains(message.origin))
          OverlayChatEntry(
            id: message.identity,
            platform: message.platform.name,
            displayName: message.userName,
            message: message.text,
            receivedAt: message.receivedAt,
            badges: [
              for (final badge in userProfile(message).badges) badge.title,
            ],
          ),
    ];
  }

  Future<void> savePreferences(ChatPreferences next) async {
    if (!_preferencesValid) {
      throw StateError(
        'Existing chat preferences are invalid and were preserved.',
      );
    }
    if (_closed) throw StateError('Chat runtime is closed.');
    _changingPreferences++;
    final saved = _filterTail
        .then((_) async {
          final hidden = <String>{};
          for (final message in List<ChatMessage>.of(_messages)) {
            if (await _isIgnored(message, policy: next)) {
              hidden.add(message.identity);
            }
          }
          await dataService.savePluginSettings('chat', next.toJson());
          preferences = next;
          _hidden
            ..clear()
            ..addAll(hidden);
          if (!_closed) notifyListeners();
        })
        .whenComplete(() => _changingPreferences--);
    _filterTail = saved.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    await saved;
  }

  Future<bool> _isIgnored(
    ChatMessage message, {
    ChatPreferences? policy,
  }) async {
    final settings = policy ?? preferences;
    if (await settings.ignores(message)) return true;
    if (settings.hideCommands) {
      for (final command in commands.commands) {
        if (command.enabled &&
            command.platforms.contains(message.platform) &&
            command.origins.contains(message.origin) &&
            await command.matchAsync(message.text) != null) {
          return true;
        }
      }
    }
    return false;
  }

  void _filterAndDispatch(ChatMessage message, {required bool isPublic}) {
    if (!preferences.hasIgnores && _changingPreferences == 0) {
      _dispatchCommand(message);
      return;
    }
    if (isPublic) _pending.add(message.identity);
    _filterTail = _filterTail.then((_) async {
      var ignored = true;
      try {
        ignored = await _isIgnored(message);
      } catch (failure) {
        error = failure;
      }
      if (_closed) return;
      _pending.remove(message.identity);
      if (ignored && _messages.any((m) => m.identity == message.identity)) {
        _hidden.add(message.identity);
      }
      if (!ignored || !preferences.preventIgnoredCommands) {
        _dispatchCommand(message);
      }
      notifyListeners();
    });
  }

  List<ChatTextPart> messageParts(ChatMessage message) =>
      chatMessageParts(message, _emotes);

  Future<void> loadTwitchEmotes() => loadEmotes(ChatPlatform.twitch);
  Future<void> loadEmotes(ChatPlatform platform) async {
    if (platform == ChatPlatform.kick) {
      // Kick's public API does not expose an emote catalog. Unicode emoji and
      // literal provider emote tokens still work; do not query other providers.
      return;
    }
    final settings = platform == ChatPlatform.twitch
        ? await loadTwitchChannelSettings(dataService)
        : await dataService.loadPluginSettings('youtube');
    final channel =
        settings[platform == ChatPlatform.twitch
                ? 'broadcasterId'
                : 'channelId']
            ?.toString() ??
        '';
    final token = settings['accessToken']?.toString() ?? '';
    final clientId = settings['clientId']?.toString() ?? '';
    final transport = JsonHttpTransport(
      baseUrl: 'https://api.twitch.tv',
      accessToken: token,
      headers: {'Client-Id': clientId},
    );
    final loaded = await emoteCatalog.load(
      platform,
      channel,
      twitch:
          platform == ChatPlatform.twitch &&
              token.isNotEmpty &&
              clientId.isNotEmpty
          ? (path, query) => transport.request('GET', path, query, null)
          : null,
    );
    if (_closed) return;
    _emotes = ChatEmoteIndex([
      ...emotes.where((e) => e.platform != platform),
      ...loaded,
    ]);
    notifyListeners();
  }

  List<ChatEmote> emotesFor(ChatPlatform platform) {
    final names = <String>{};
    return [
      for (final emote in emotes)
        if (emote.supports(platform) && names.add(emote.name)) emote,
    ];
  }

  List<ChatEmote> suggestEmotes(String prefix, ChatPlatform platform) =>
      emotesFor(platform)
          .where(
            (emote) =>
                emote.supports(platform) &&
                emote.name.toLowerCase().startsWith(prefix.toLowerCase()),
          )
          .take(12)
          .toList();

  List<ChatCompletion> composerCompletions(ChatPlatform platform) => [
    ...chatLocalActions,
    for (final action in actionsFor(ChatActionScope.global, platform))
      ChatCompletion(
        '/action:${action.id}',
        '${action.label} - run automation',
        'action',
      ),
    ...commandCompletions(commands.commands, platform),
    for (final emote in emotesFor(platform))
      ChatCompletion(emote.text, emote.name, 'emote'),
  ];

  Future<void>? _starting;
  Future<void> start() => _starting ??= _start();
  Future<void> _start() async {
    if (_subscriptions.isNotEmpty || _closed) return;
    await refreshIdentities();
    await commands.load();
    try {
      final saved = await dataService.loadPluginSettings('chat');
      if (saved.isNotEmpty || await dataService.pluginSettingsExist('chat')) {
        preferences = ChatPreferences.fromJson(saved);
      }
    } catch (failure) {
      _preferencesValid = false;
      error = failure;
    }
    try {
      final saved = await dataService.loadPluginSettings('chat-actions');
      if (saved.isNotEmpty ||
          await dataService.pluginSettingsExist('chat-actions')) {
        if (saved['version'] != 1) {
          throw const FormatException('Unsupported chat actions version.');
        }
        final actions = (saved['actions'] as List)
            .map(
              (a) => ConfiguredChatAction.fromJson(
                Map<String, dynamic>.from(a as Map),
              ),
            )
            .toList();
        if (actions.length > 100 ||
            actions.map((a) => a.id).toSet().length != actions.length) {
          throw const FormatException('Invalid chat action list.');
        }
        _configuredActions = List.unmodifiable(actions);
      }
    } catch (failure) {
      _actionsValid = false;
      error = failure;
    }
    if (_closed) return;
    _subscriptions.addAll(subscribeTwitchChat(this));
    _subscriptions.addAll(subscribeYoutubeChat(this));
    _subscriptions.addAll(subscribeKickChat(this));
  }

  @override
  Set<String> botIdentities(ChatPlatform platform) =>
      _botIds[platform] ?? const {};
  @override
  String channelIdentity(ChatPlatform platform) =>
      platform == ChatPlatform.twitch ? _twitchChannelId : _liveChatId;

  Future<void> refreshIdentities() async {
    final twitch = await loadTwitchChannelSettings(dataService);
    final bot = await TwitchAccountAuthService(
      dataService: dataService,
    ).loadAccount('bot');
    final youtube = await dataService.loadPluginSettings('youtube');
    _twitchChannelId = twitch['broadcasterId']?.toString() ?? '';
    _botIds[ChatPlatform.twitch] = {
      if (bot?.config['twitchId'] case final String id when id.isNotEmpty) id,
      if (twitch['moderatorId'] case final String id
          when id.isNotEmpty && id != _twitchChannelId)
        id,
    };
    _botIds[ChatPlatform.youtube] = {
      if (youtube['channelId'] case final String id when id.isNotEmpty) id,
    };
    _liveChatId =
        youtubeLiveChatId?.call() ?? youtube['liveChatId']?.toString() ?? '';
  }

  @override
  void ingest(ChatMessage message) {
    if (_closed) return;
    if (message.id.isNotEmpty && !_seen.add(message.identity)) return;
    if (_seen.length > 4096) _seen.remove(_seen.first);
    if (message.origin == ChatOrigin.whisper ||
        message.origin == ChatOrigin.botWhisper) {
      _filterAndDispatch(message, isPublic: false);
      return; // Private inputs never enter the public history, dock or overlay.
    }
    final room = '${message.platform.name}:${message.channelId}';
    final cutoff = [
      _clearBefore['$room:*'],
      _clearBefore['$room:${message.userId}'],
    ].nonNulls;
    if (_deletedIds.contains('$room:${message.id}') ||
        _deletedIds.contains('${message.platform.name}:*:${message.id}') ||
        (message.publishedAt != null &&
            cutoff.any((time) => !message.publishedAt!.isAfter(time)))) {
      message = message.markDeleted();
    }
    _messages.add(message);
    while (_messages.length > historyLimit) {
      final removed = _messages.removeAt(0);
      _hidden.remove(removed.identity);
      _pending.remove(removed.identity);
    }
    _filterAndDispatch(message, isPublic: true);
    notifyListeners();
  }

  void _dispatchCommand(ChatMessage message) {
    unawaited(
      commands.handle(message).catchError((Object failure) {
        error = failure;
        if (!_closed) notifyListeners();
      }),
    );
  }

  void clearHistory() {
    _messages.clear();
    _events.clear();
    _hidden.clear();
    _pending.clear();
    notifyListeners();
  }

  @override
  void markUserDeleted(
    ChatPlatform platform, {
    String? channelId,
    String? userId,
    DateTime? before,
  }) {
    if (channelId == null || channelId.isEmpty) return;
    final cutoff = before ?? DateTime.now();
    final key = '${platform.name}:$channelId:${userId ?? '*'}';
    if (_clearBefore[key] == null || _clearBefore[key]!.isBefore(cutoff)) {
      _clearBefore[key] = cutoff;
    }
    if (_clearBefore.length > 4096) {
      _clearBefore.remove(_clearBefore.keys.first);
    }
    for (var i = 0; i < _messages.length; i++) {
      final message = _messages[i];
      if (message.platform == platform &&
          message.channelId == channelId &&
          (userId == null || message.userId == userId) &&
          (message.publishedAt == null ||
              !message.publishedAt!.isAfter(cutoff))) {
        _messages[i] = message.markDeleted();
      }
    }
    if (!_closed) notifyListeners();
  }

  @override
  void markDeleted(ChatPlatform platform, String id, {String? channelId}) {
    if (id.isEmpty) return;
    _deletedIds.add('${platform.name}:${channelId ?? '*'}:$id');
    if (_deletedIds.length > 4096) _deletedIds.remove(_deletedIds.first);
    for (var i = 0; i < _messages.length; i++) {
      final message = _messages[i];
      if (message.platform == platform &&
          message.id == id &&
          (channelId == null || message.channelId == channelId)) {
        _messages[i] = message.markDeleted();
      }
    }
    if (!_closed) notifyListeners();
  }

  Future<ChatDeliveryResult> sendMany(
    Map<ChatPlatform, ChatSendAccount> targets,
    String text,
  ) async {
    if (_closed) throw StateError('Chat is closed.');
    if (targets.isEmpty) {
      throw const FormatException('Select a chat destination.');
    }
    final selected = Map<ChatPlatform, ChatSendAccount>.of(targets);
    // Validate every destination before the first side effect. Shortcuts execute
    // on one explicit platform; they are not broadcast as if they were text.
    if (text.trimLeft().startsWith('/') && selected.length > 1) {
      throw const FormatException(
        'Run chat shortcuts on one platform at a time.',
      );
    }
    for (final entry in selected.entries) {
      delivery.validateSend(entry.key, text.trim(), entry.value);
    }
    final results = await Future.wait(
      selected.entries.map((entry) async {
        try {
          await send(entry.key, text, account: entry.value);
          return MapEntry(entry.key, true);
        } catch (_) {
          return MapEntry(entry.key, false);
        }
      }),
    );
    return ChatDeliveryResult(Map.fromEntries(results));
  }

  Future<void> send(
    ChatPlatform platform,
    String text, {
    ChatSendAccount account = ChatSendAccount.broadcaster,
  }) => delivery.send(platform, text, account: account);
  List<ChatQuickAction> quickActionsFor(ChatMessage message) =>
      delivery.quickActionsFor(message);
  Future<void> quickAction(
    ChatMessage message,
    ChatQuickAction action, {
    String reason = '',
  }) => delivery.quickAction(message, action, reason: reason);

  Future<void> close() async {
    _closed = true;
    await profiles.close();
    try {
      await _starting;
    } catch (_) {
      /* Startup errors remain visible to the caller. */
    }
    await Future.wait(_subscriptions.map((s) => s.cancel()));
    _subscriptions.clear();
    await _filterTail;
    await commands.close();
    dispose();
  }
}
