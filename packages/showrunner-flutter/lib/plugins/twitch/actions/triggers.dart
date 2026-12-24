part of '../actions.dart';

/// Every Twitch trigger, named after what happened on the channel.
const _twitchTriggerNames = {
  'chat': 'Chat Message Received',
  'firstTimeChat': 'First-Time Chat Message Received',
  'follow': 'Viewer Followed',
  'subscription': 'Viewer Subscribed',
  'giftedSub': 'Subscriptions Gifted',
  'bits': 'Bits Cheered',
  'redemption': 'Channel Points Redeemed',
  'watchstreak': 'Watch Streak Shared',
  'walkon': 'Viewer Walk-On',
  'raid': 'Incoming Raid',
  'raidOut': 'Outgoing Raid',
  'raidStarted': 'Raid Started',
  'raidCanceled': 'Raid Canceled',
  'beforeRaid': 'Raid About to Start',
  'hypeTrainStarted': 'Hype Train Started',
  'hypeTrainLevelUp': 'Hype Train Progressed',
  'hypeTrainEnded': 'Hype Train Ended',
  'pollStarted': 'Poll Started',
  'pollProgress': 'Poll Updated',
  'pollEnded': 'Poll Ended',
  'predictionStarted': 'Prediction Started',
  'predictionProgress': 'Prediction Updated',
  'predictionLocked': 'Prediction Locked',
  'predictionSettled': 'Prediction Ended',
  'shoutoutSent': 'Shoutout Sent',
  'shoutoutReceived': 'Shoutout Received',
  'adSchedule': 'Ad Schedule Updated',
  'adStarted': 'Ad Break Started',
  'adEnded': 'Ad Break Ended',
  'ban': 'Viewer Banned',
  'timeout': 'Viewer Timed Out',
  'warningSent': 'Viewer Warned',
  'warningAcknowledged': 'Warning Acknowledged',
  'autoModMessageHeld': 'AutoMod Message Held',
  'autoModMessageUpdated': 'AutoMod Message Updated',
  'autoModSettingsUpdated': 'AutoMod Settings Updated',
  'autoModTermsUpdated': 'AutoMod Terms Updated',
};

DartTriggerContract _twitchTrigger(
  String eventId,
  DartPluginEventHub? eventHub,
) {
  switch (eventId) {
    case 'chat':
      return TriggerSpec<ChatTriggerFilter, TwitchChatMessageEvent>(
        pluginId: PluginId('twitch'),
        triggerId: TriggerId(eventId),
        displayName: _twitchTriggerNames[eventId]!,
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
        eventHub,
        _chatEventSchema,
        TwitchChatMessageEvent.fromRuntime,
      );
    case 'ban':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _viewerEventSchema,
        TwitchViewerEvent.fromRuntime,
      );
    case 'timeout':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _viewerEventSchema,
        TwitchViewerEvent.fromRuntime,
      );
    case 'bits':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _bitsEventSchema,
        TwitchBitsEvent.fromRuntime,
      );
    case 'subscription':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _subscriptionEventSchema,
        TwitchSubscriptionEvent.fromRuntime,
      );
    case 'giftedSub':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _giftedSubscriptionEventSchema,
        TwitchGiftedSubscriptionEvent.fromRuntime,
      );
    case 'follow':
      return _emptyTwitchTrigger(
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
        eventHub,
        _moderationEventSchema,
        TwitchModerationEvent.fromRuntime,
      );
    case 'redemption':
      return TriggerSpec<TwitchRedemptionTriggerConfig, TwitchRedemptionEvent>(
        pluginId: PluginId('twitch'),
        triggerId: TriggerId(eventId),
        displayName: _twitchTriggerNames[eventId]!,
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
        eventHub,
        _predictionEventSchema,
        TwitchPredictionEvent.fromRuntime,
      );
    case 'pollProgress':
    case 'pollStarted':
    case 'pollEnded':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _pollEventSchema,
        TwitchPollEvent.fromRuntime,
      );
    case 'raid':
    case 'raidOut':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _raidEventSchema,
        TwitchRaidEvent.fromRuntime,
      );
    case 'raidStarted':
    case 'raidCanceled':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        eventId == 'raidStarted'
            ? _raidStartedEventSchema
            : _raidTargetEventSchema,
        TwitchRaidTargetEvent.fromRuntime,
      );
    case 'beforeRaid':
      return TriggerSpec<TwitchRaidCountdownConfig, TwitchRaidTargetEvent>(
        pluginId: PluginId('twitch'),
        triggerId: TriggerId(eventId),
        displayName: _twitchTriggerNames[eventId]!,
        configSchema: _raidCountdownSchema,
        configCodec: twitchRaidCountdownConfigCodec,
        listen: () => const Stream.empty(),
        listenForConfig: (config) => _raidCountdownEvents(eventHub, config),
        eventSchema: _raidStartedEventSchema,
        eventDecoder: TwitchRaidTargetEvent.fromRuntime,
        eventEncoder: _encodeTwitchEvent,
      );
    case 'walkon':
      return TriggerSpec<TwitchWalkOnConfig, TwitchViewerEvent>(
        pluginId: PluginId('twitch'),
        triggerId: TriggerId(eventId),
        displayName: _twitchTriggerNames[eventId]!,
        configSchema: _walkOnSchema,
        configCodec: twitchWalkOnConfigCodec,
        listen: () => _twitchEventStream(
          eventHub,
          eventId,
          TwitchViewerEvent.fromRuntime,
        ),
        eventSchema: _viewerEventSchema,
        eventDecoder: TwitchViewerEvent.fromRuntime,
        eventEncoder: _encodeTwitchEvent,
        matches: (config, event) => config.matches(event),
      );
    case 'watchstreak':
      return TriggerSpec<TwitchWatchStreakConfig, TwitchWatchStreakEvent>(
        pluginId: PluginId('twitch'),
        triggerId: TriggerId(eventId),
        displayName: _twitchTriggerNames[eventId]!,
        configSchema: _watchStreakSchema,
        configCodec: twitchWatchStreakConfigCodec,
        listen: () => _twitchEventStream(
          eventHub,
          eventId,
          TwitchWatchStreakEvent.fromRuntime,
        ),
        eventSchema: _watchStreakEventSchema,
        eventDecoder: TwitchWatchStreakEvent.fromRuntime,
        eventEncoder: _encodeTwitchEvent,
        matches: (config, event) => (event.streak ?? 0) >= config.minimum,
      );
    case 'shoutoutSent':
    case 'shoutoutReceived':
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _viewerEventSchema,
        TwitchViewerEvent.fromRuntime,
      );
    default:
      return _emptyTwitchTrigger(
        eventId,
        eventHub,
        _twitchEventSchemas[eventId] ?? _eventTypeSchema,
        TwitchEventTypeEvent.fromRuntime,
      );
  }
}

/// Twitch starts a raid 90 seconds after it is announced, unless the
/// broadcaster sends it earlier or cancels it.
const _raidCountdown = Duration(seconds: 90);

Stream<TwitchRaidTargetEvent> _raidCountdownEvents(
  DartPluginEventHub? eventHub,
  TwitchRaidCountdownConfig config,
) {
  if (eventHub == null) return const Stream.empty();
  Timer? timer;
  final subscriptions = <StreamSubscription<RuntimeMap>>[];
  late final StreamController<TwitchRaidTargetEvent> events;
  events = StreamController(
    onListen: () {
      subscriptions.add(
        eventHub.stream('raidStarted').listen((raid) {
          timer?.cancel();
          final wait =
              _raidCountdown -
              Duration(milliseconds: (config.advance * 1000).round());
          timer = Timer(
            wait.isNegative ? Duration.zero : wait,
            () => events.add(TwitchRaidTargetEvent.fromRuntime(raid)),
          );
        }),
      );
      for (final ended in const ['raidCanceled', 'raidOut']) {
        subscriptions.add(
          eventHub.stream(ended).listen((_) => timer?.cancel()),
        );
      }
    },
    onCancel: () async {
      timer?.cancel();
      await Future.wait(subscriptions.map((item) => item.cancel()));
    },
  );
  return events.stream;
}

TriggerSpec<TwitchEmptyConfig, T> _emptyTwitchTrigger<T>(
  String eventId,
  DartPluginEventHub? eventHub,
  DartDataInputSchema schema,
  T Function(RuntimeMap) decode,
) => TriggerSpec<TwitchEmptyConfig, T>(
  pluginId: PluginId('twitch'),
  triggerId: TriggerId(eventId),
  displayName: _twitchTriggerNames[eventId]!,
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
  TwitchWatchStreakEvent value => {
    'viewerId': value.viewerId,
    if (value.viewerName != null) 'viewerName': value.viewerName,
    if (value.streak != null) 'streak': value.streak,
    if (value.channelPoints != null) 'channelPoints': value.channelPoints,
    if (value.message != null) 'message': value.message,
  },
  TwitchRaidTargetEvent value => {
    if (value.targetBroadcasterId != null)
      'targetBroadcasterId': value.targetBroadcasterId,
    if (value.targetName != null) 'targetName': value.targetName,
    if (value.viewers != null) 'viewers': value.viewers,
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
