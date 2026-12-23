part of '../actions.dart';

DartTriggerContract _twitchTrigger(
  String eventId,
  DartPluginEventHub? eventHub,
) {
  switch (eventId) {
    case 'chat':
      return TriggerSpec<ChatTriggerFilter, TwitchChatMessageEvent>(
        pluginId: PluginId('twitch'),
        triggerId: TriggerId(eventId),
        displayName: 'Chat Message',
        configSchema: _twitchObject('Chat filter', [
          DartDataInputSchema(
            label: 'Command',
            key: 'command',
            kind: DartDataInputKind.object,
            fields: [
              _twitchText('Match (empty accepts all)', 'match'),
              DartDataInputSchema(
                label: 'Mode',
                key: 'mode',
                kind: DartDataInputKind.enumeration,
                options: ['command', 'exact', 'startsWith', 'contains'],
                defaultValue: 'command',
              ),
              DartDataInputSchema(
                label: 'Aliases',
                key: 'aliases',
                kind: DartDataInputKind.array,
                itemKind: DartDataInputKind.text,
              ),
              DartDataInputSchema(
                label: 'Case sensitive',
                key: 'caseSensitive',
                kind: DartDataInputKind.boolean,
                defaultValue: false,
              ),
              DartDataInputSchema(
                label: 'Require arguments',
                key: 'hasMessage',
                kind: DartDataInputKind.boolean,
                defaultValue: false,
              ),
            ],
          ),
        ]),
        configCodec: TwitchConfigCodec(
          ChatTriggerFilter.new,
          (filter) => filter.source,
        ),
        listen: () => _twitchEventStream(
          eventHub,
          eventId,
          TwitchChatMessageEvent.fromRuntime,
        ),
        eventSchema: _chatEventSchema,
        eventDecoder: TwitchChatMessageEvent.fromRuntime,
        eventEncoder: _encodeTwitchEvent,
        matches: (filter, message) => filter.matches(message.message ?? ''),
      );
    case 'firstTimeChat':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _chatEventSchema,
        TwitchChatMessageEvent.fromRuntime,
      );
    case 'ban':
      return _emptyTwitchTrigger(
        eventId,
        'Viewer Banned',
        eventHub,
        _viewerEventSchema,
        TwitchViewerEvent.fromRuntime,
      );
    case 'timeout':
      return _emptyTwitchTrigger(
        eventId,
        'Viewer Timed Out',
        eventHub,
        _viewerEventSchema,
        TwitchViewerEvent.fromRuntime,
      );
    case 'bits':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _bitsEventSchema,
        TwitchBitsEvent.fromRuntime,
      );
    case 'subscription':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _subscriptionEventSchema,
        TwitchSubscriptionEvent.fromRuntime,
      );
    case 'giftedSub':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _giftedSubscriptionEventSchema,
        TwitchGiftedSubscriptionEvent.fromRuntime,
      );
    case 'follow':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _viewerEventSchema,
        TwitchViewerEvent.fromRuntime,
      );
    case 'warningSent':
    case 'warningAcknowledged':
    case 'autoModMessageHeld':
    case 'autoModMessageUpdated':
    case 'autoModSettingsUpdated':
    case 'autoModTermsUpdated':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _moderationEventSchema,
        TwitchModerationEvent.fromRuntime,
      );
    case 'redemption':
      return TriggerSpec<TwitchRedemptionTriggerConfig, TwitchRedemptionEvent>(
        pluginId: PluginId('twitch'),
        triggerId: TriggerId(eventId),
        displayName: eventId,
        listen: () => _twitchEventStream(
          eventHub,
          eventId,
          TwitchRedemptionEvent.fromRuntime,
        ),
        configSchema: _redemptionTriggerSchema,
        eventSchema: _redemptionEventSchema,
        eventDecoder: TwitchRedemptionEvent.fromRuntime,
        eventEncoder: (event) => _encodeTwitchEvent(event),
        configCodec: twitchRedemptionTriggerConfigCodec,
        matches: _matchesRedemption,
      );
    case 'predictionProgress':
    case 'predictionStarted':
    case 'predictionLocked':
    case 'predictionSettled':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _predictionEventSchema,
        TwitchPredictionEvent.fromRuntime,
      );
    case 'pollProgress':
    case 'pollStarted':
    case 'pollEnded':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _pollEventSchema,
        TwitchPollEvent.fromRuntime,
      );
    case 'raid':
    case 'raidOut':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _raidEventSchema,
        TwitchRaidEvent.fromRuntime,
      );
    case 'raidStarted':
    case 'raidCanceled':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _eventTypeSchema,
        TwitchEventTypeEvent.fromRuntime,
      );
    case 'shoutoutSent':
    case 'shoutoutReceived':
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _viewerEventSchema,
        TwitchViewerEvent.fromRuntime,
      );
    default:
      return _emptyTwitchTrigger(
        eventId,
        eventId,
        eventHub,
        _twitchEventSchemas[eventId] ?? _eventTypeSchema,
        TwitchEventTypeEvent.fromRuntime,
      );
  }
}

TriggerSpec<TwitchEmptyConfig, T> _emptyTwitchTrigger<T>(
  String eventId,
  String displayName,
  DartPluginEventHub? eventHub,
  DartDataInputSchema schema,
  T Function(RuntimeMap) decode,
) => TriggerSpec<TwitchEmptyConfig, T>(
  pluginId: PluginId('twitch'),
  triggerId: TriggerId(eventId),
  displayName: displayName,
  listen: () => _twitchEventStream(eventHub, eventId, decode),
  eventSchema: schema,
  eventDecoder: decode,
  eventEncoder: (event) => _encodeTwitchEvent(event),
  configCodec: twitchEmptyConfigCodec,
);

RuntimeMap _encodeTwitchEvent(Object? event) => switch (event) {
  TwitchChatMessageEvent value => {
    'viewerId': value.viewerId,
    if (value.viewerName != null) 'viewerName': value.viewerName,
    if (value.platform != null) 'platform': value.platform,
    if (value.message != null) 'message': value.message,
    if (value.messageId != null) 'messageId': value.messageId,
    if (value.badges != null) 'badges': value.badges,
  },
  TwitchBitsEvent value => {
    'viewerId': value.viewerId,
    if (value.viewerName != null) 'viewerName': value.viewerName,
    if (value.bits != null) 'bits': value.bits,
    if (value.message != null) 'message': value.message,
  },
  TwitchSubscriptionEvent value => {
    'viewerId': value.viewerId,
    if (value.viewerName != null) 'viewerName': value.viewerName,
    if (value.tier != null) 'tier': value.tier,
    if (value.totalMonths != null) 'totalMonths': value.totalMonths,
    if (value.streakMonths != null) 'streakMonths': value.streakMonths,
    if (value.message != null) 'message': value.message,
  },
  TwitchGiftedSubscriptionEvent value => {
    'gifterId': value.gifterId,
    if (value.gifterName != null) 'gifterName': value.gifterName,
    if (value.tier != null) 'tier': value.tier,
    if (value.subs != null) 'subs': value.subs,
  },
  TwitchRedemptionEvent value => {
    'viewerId': value.viewerId,
    if (value.viewerName != null) 'viewerName': value.viewerName,
    if (value.rewardId != null) 'rewardId': value.rewardId,
    if (value.rewardName != null) 'rewardName': value.rewardName,
    if (value.userInput != null) 'userInput': value.userInput,
    if (value.redemptionId != null) 'redemptionId': value.redemptionId,
  },
  TwitchViewerEvent value => {
    'viewerId': value.viewerId,
    if (value.viewerName != null) 'viewerName': value.viewerName,
  },
  TwitchModerationEvent value => value.toRuntime(),
  TwitchPredictionEvent value => {
    if (value.predictionId != null) 'predictionId': value.predictionId,
    if (value.winningOutcomeId != null)
      'winningOutcomeId': value.winningOutcomeId,
    'outcomes': value.outcomes,
    if (value.startedAt != null) 'startedAt': value.startedAt,
    if (value.locksAt != null) 'locksAt': value.locksAt,
    if (value.endedAt != null) 'endedAt': value.endedAt,
    if (value.title != null) 'title': value.title,
    if (value.status != null) 'status': value.status,
  },
  TwitchPollEvent value => {
    if (value.pollId != null) 'pollId': value.pollId,
    'choices': value.choices,
    if (value.startedAt != null) 'startedAt': value.startedAt,
    if (value.endsAt != null) 'endsAt': value.endsAt,
    if (value.endedAt != null) 'endedAt': value.endedAt,
    if (value.title != null) 'title': value.title,
    if (value.status != null) 'status': value.status,
  },
  TwitchRaidEvent value => {
    if (value.viewerId != null) 'viewerId': value.viewerId,
    if (value.viewerName != null) 'viewerName': value.viewerName,
    if (value.targetBroadcasterId != null)
      'targetBroadcasterId': value.targetBroadcasterId,
    if (value.viewers != null) 'viewers': value.viewers,
  },
  TwitchEventTypeEvent value => {
    if (value.eventType != null) 'eventType': value.eventType,
  },
  _ => throw StateError('Unsupported Twitch event type: ${event.runtimeType}'),
};
