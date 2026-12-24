part of '../actions.dart';

DartDataInputSchema _twitchObject(
  String label,
  List<DartDataInputSchema> fields,
) => DartDataInputSchema(
  label: label,
  kind: DartDataInputKind.object,
  fields: fields,
);

DartDataInputSchema _twitchText(
  String label,
  String key, {
  bool required = false,
  bool multiline = false,
  bool secret = false,
}) => DartDataInputSchema(
  label: label,
  key: key,
  kind: multiline ? DartDataInputKind.multilineText : DartDataInputKind.text,
  required: required,
  multiline: multiline,
  secret: secret,
);

final _broadcaster = _twitchText('Broadcaster ID', 'broadcasterId');
final _moderator = _twitchText('Moderator ID', 'moderatorId');
final _identities = <DartDataInputSchema>[_broadcaster, _moderator];

final _clipSchema = _twitchObject('Twitch clip', [
  _broadcaster,
  DartDataInputSchema(
    label: 'Create after delay',
    key: 'createAfterDelay',
    kind: DartDataInputKind.boolean,
    defaultValue: true,
  ),
]);

final _markerSchema = _twitchObject('Twitch stream marker', [
  _broadcaster,
  _twitchText('Marker name', 'markerName', required: true),
]);

final _adSchema = _twitchObject('Twitch ad', [
  _broadcaster,
  DartDataInputSchema(
    label: 'Duration (seconds)',
    key: 'duration',
    kind: DartDataInputKind.number,
    required: true,
    defaultValue: 30,
  ),
]);

final _predictionSchema = _twitchObject('Twitch prediction', [
  _broadcaster,
  _twitchText('Title', 'title', required: true),
  DartDataInputSchema(
    label: 'Duration (seconds)',
    key: 'duration',
    kind: DartDataInputKind.number,
    required: true,
    defaultValue: 30,
  ),
  DartDataInputSchema(
    label: 'Outcomes',
    key: 'outcomes',
    kind: DartDataInputKind.array,
    itemKind: DartDataInputKind.text,
    required: true,
  ),
]);

final _chatSchema = _twitchObject('Twitch chat message', [
  ..._identities,
  DartDataInputSchema(
    label: 'Send as',
    key: 'account',
    kind: DartDataInputKind.enumeration,
    options: ['broadcaster', 'bot'],
    defaultValue: 'broadcaster',
  ),
  _twitchText('Message', 'message', required: true, multiline: true),
]);

final _chatEventSchema = _twitchObject('Twitch chat message event', [
  _twitchText('Viewer ID', 'viewerId', required: true),
  _twitchText('Viewer Name', 'viewerName', required: true),
  _twitchText('Platform', 'platform', required: true),
  _twitchText('Message', 'message', required: true, multiline: true),
  _twitchText('Message ID', 'messageId', required: true),
  _twitchText('Badges', 'badges'),
]);

final _viewerEventSchema = _twitchObject('Twitch viewer event', [
  _twitchText('Viewer ID', 'viewerId', required: true),
  _twitchText('Viewer Name', 'viewerName'),
]);

final _bitsEventSchema = _twitchObject('Twitch bits event', [
  _twitchText('Viewer ID', 'viewerId', required: true),
  _twitchText('Viewer Name', 'viewerName'),
  DartDataInputSchema(
    label: 'Bits',
    key: 'bits',
    kind: DartDataInputKind.number,
    required: true,
  ),
  _twitchText('Message', 'message'),
]);

final _subscriptionEventSchema = _twitchObject('Twitch subscription event', [
  _twitchText('Viewer ID', 'viewerId', required: true),
  _twitchText('Viewer Name', 'viewerName'),
  DartDataInputSchema(
    label: 'Tier',
    key: 'tier',
    kind: DartDataInputKind.number,
    required: true,
  ),
  DartDataInputSchema(
    label: 'Total Months',
    key: 'totalMonths',
    kind: DartDataInputKind.number,
  ),
  DartDataInputSchema(
    label: 'Streak Months',
    key: 'streakMonths',
    kind: DartDataInputKind.number,
  ),
  _twitchText('Message', 'message'),
]);

final _giftedSubscriptionEventSchema =
    _twitchObject('Twitch gifted subscription event', [
      _twitchText('Gifter ID', 'gifterId', required: true),
      _twitchText('Gifter Name', 'gifterName'),
      DartDataInputSchema(
        label: 'Tier',
        key: 'tier',
        kind: DartDataInputKind.number,
        required: true,
      ),
      DartDataInputSchema(
        label: 'Subscriptions',
        key: 'subs',
        kind: DartDataInputKind.number,
        required: true,
      ),
    ]);

final _redemptionEventSchema = _twitchObject('Twitch redemption event', [
  _twitchText('Viewer ID', 'viewerId', required: true),
  _twitchText('Viewer Name', 'viewerName'),
  _twitchText('Reward ID', 'rewardId'),
  _twitchText('Reward Name', 'rewardName'),
  _twitchText('User Input', 'userInput'),
  _twitchText('Redemption ID', 'redemptionId'),
]);

final _predictionEventSchema = _twitchObject('Twitch prediction event', [
  _twitchText('Prediction ID', 'predictionId'),
  _twitchText('Title', 'title'),
  _twitchText('Status', 'status'),
  _twitchText('winningOutcomeId', 'winningOutcomeId'),
  _twitchText('startedAt', 'startedAt'),
  _twitchText('locksAt', 'locksAt'),
  _twitchText('endedAt', 'endedAt'),
  DartDataInputSchema(
    label: 'outcomes',
    key: 'outcomes',
    kind: DartDataInputKind.array,
    itemKind: DartDataInputKind.object,
  ),
]);

final _pollEventSchema = _twitchObject('Twitch poll event', [
  _twitchText('Poll ID', 'pollId'),
  _twitchText('Title', 'title'),
  _twitchText('Status', 'status'),
  _twitchText('startedAt', 'startedAt'),
  _twitchText('endsAt', 'endsAt'),
  _twitchText('endedAt', 'endedAt'),
  DartDataInputSchema(
    label: 'choices',
    key: 'choices',
    kind: DartDataInputKind.array,
    itemKind: DartDataInputKind.object,
  ),
]);

final _raidEventSchema = _twitchObject('Twitch raid event', [
  _twitchText('Viewer ID', 'viewerId'),
  _twitchText('Viewer Name', 'viewerName'),
  _twitchText('Target Broadcaster ID', 'targetBroadcasterId'),
  DartDataInputSchema(
    label: 'Viewers',
    key: 'viewers',
    kind: DartDataInputKind.number,
  ),
]);

final _raidTargetEventSchema = _twitchObject('Twitch raid target event', [
  _twitchText('Target Broadcaster ID', 'targetBroadcasterId'),
  _twitchText('Target Name', 'targetName'),
]);

final _raidStartedEventSchema = _twitchObject('Twitch raid started event', [
  ..._raidTargetEventSchema.fields,
  DartDataInputSchema(
    label: 'Viewers',
    key: 'viewers',
    kind: DartDataInputKind.number,
  ),
]);

final _raidCountdownSchema = _twitchObject('Raid countdown', [
  DartDataInputSchema(
    label: 'Seconds before the raid starts',
    key: 'advance',
    kind: DartDataInputKind.number,
    required: true,
    defaultValue: TwitchRaidCountdownConfig.defaultAdvance,
  ),
]);

final _walkOnSchema = _twitchObject('Walk-on filter', [
  DartDataInputSchema(
    label: 'Viewer names (empty accepts all)',
    key: 'viewers',
    kind: DartDataInputKind.array,
    itemKind: DartDataInputKind.text,
  ),
]);

final _watchStreakSchema = _twitchObject('Watch streak filter', [
  DartDataInputSchema(
    label: 'Minimum streak',
    key: 'minimum',
    kind: DartDataInputKind.number,
    defaultValue: 0,
  ),
]);

final _watchStreakEventSchema = _twitchObject('Twitch watch streak event', [
  ..._viewerEventSchema.fields,
  DartDataInputSchema(
    label: 'Streak',
    key: 'streak',
    kind: DartDataInputKind.number,
  ),
  DartDataInputSchema(
    label: 'Channel Points',
    key: 'channelPoints',
    kind: DartDataInputKind.number,
  ),
  _twitchText('Message', 'message'),
]);

final _eventTypeSchema = _twitchObject('Twitch event', [
  _twitchText('Event Type', 'eventType', required: true),
]);

final _twitchEventSchemas = <String, DartDataInputSchema>{
  'chat': _chatEventSchema,
  'ban': _viewerEventSchema,
  'timeout': _viewerEventSchema,
  'firstTimeChat': _chatEventSchema,
  'bits': _bitsEventSchema,
  'subscription': _subscriptionEventSchema,
  'giftedSub': _giftedSubscriptionEventSchema,
  'follow': _viewerEventSchema,
  'redemption': _redemptionEventSchema,
  'predictionStarted': _predictionEventSchema,
  'predictionProgress': _predictionEventSchema,
  'predictionLocked': _predictionEventSchema,
  'predictionSettled': _predictionEventSchema,
  'pollStarted': _pollEventSchema,
  'pollProgress': _pollEventSchema,
  'pollEnded': _pollEventSchema,
  'raid': _raidEventSchema,
  'raidOut': _raidEventSchema,
  'shoutoutSent': _viewerEventSchema,
  'shoutoutReceived': _viewerEventSchema,
};

final _announcementSchema = _twitchObject('Twitch announcement', [
  ..._identities,
  _twitchText('Message', 'message', required: true),
  DartDataInputSchema(
    label: 'Color',
    key: 'color',
    kind: DartDataInputKind.enumeration,
    options: ['primary', 'blue', 'green', 'orange', 'purple'],
    defaultValue: 'primary',
  ),
]);

final _shoutoutSchema = _twitchObject('Twitch shoutout', [
  ..._identities,
  _twitchText('Target broadcaster ID', 'streamer', required: true),
]);

final _streamInfoSchema = _twitchObject('Twitch stream info', [
  _broadcaster,
  _twitchText('Title', 'title'),
  _twitchText('Category ID', 'categoryId'),
  DartDataInputSchema(
    label: 'Tags',
    key: 'tags',
    kind: DartDataInputKind.array,
    itemKind: DartDataInputKind.text,
  ),
]);

final _pollSchema = _twitchObject('Twitch poll', [
  _broadcaster,
  _twitchText('Title', 'title', required: true),
  DartDataInputSchema(
    label: 'Duration (seconds)',
    key: 'duration',
    kind: DartDataInputKind.number,
    required: true,
    defaultValue: 30,
  ),
  DartDataInputSchema(
    label: 'Choices',
    key: 'choices',
    kind: DartDataInputKind.array,
    itemKind: DartDataInputKind.text,
    required: true,
  ),
]);

final _raidSchema = _twitchObject('Twitch raid', [
  _broadcaster,
  _twitchText('Target broadcaster ID', 'target', required: true),
]);

final _cancelRaidSchema = _twitchObject('Twitch raid cancellation', [
  _broadcaster,
]);

final _listRewardsSchema = _twitchObject('Twitch channel point rewards', [
  _broadcaster,
  DartDataInputSchema(
    label: 'Only manageable rewards',
    key: 'onlyManageable',
    kind: DartDataInputKind.boolean,
  ),
]);

final _rewardIdSchema = _twitchObject('Twitch channel point reward', [
  _broadcaster,
  _twitchText('Reward ID', 'rewardId', required: true),
]);

final _rewardFields = <DartDataInputSchema>[
  _broadcaster,
  _twitchText('Title', 'title', required: true),
  _twitchText('Prompt', 'prompt', multiline: true),
  DartDataInputSchema(
    label: 'Background color',
    key: 'backgroundColor',
    kind: DartDataInputKind.color,
    defaultValue: '#9147ff',
  ),
  DartDataInputSchema(
    label: 'Cost',
    key: 'cost',
    kind: DartDataInputKind.number,
    required: true,
    defaultValue: 1,
  ),
  DartDataInputSchema(
    label: 'User input required',
    key: 'userInputRequired',
    kind: DartDataInputKind.boolean,
  ),
  DartDataInputSchema(
    label: 'Skip request queue',
    key: 'skipQueue',
    kind: DartDataInputKind.boolean,
  ),
  DartDataInputSchema(
    label: 'Enabled',
    key: 'isEnabled',
    kind: DartDataInputKind.boolean,
    defaultValue: true,
  ),
  DartDataInputSchema(
    label: 'Max redemptions per stream',
    key: 'maxRedemptionsPerStream',
    kind: DartDataInputKind.number,
  ),
  DartDataInputSchema(
    label: 'Max redemptions per user per stream',
    key: 'maxRedemptionsPerUserPerStream',
    kind: DartDataInputKind.number,
  ),
  DartDataInputSchema(
    label: 'Global cooldown (seconds)',
    key: 'cooldown',
    kind: DartDataInputKind.number,
  ),
];

final _createRewardSchema = _twitchObject(
  'Twitch channel point reward',
  _rewardFields,
);
final _updateRewardSchema =
    _twitchObject('Twitch channel point reward update', [
      _broadcaster,
      _twitchText('Reward ID', 'rewardId', required: true),
      ..._rewardFields.skip(1),
    ]);

final _redemptionSchema = _twitchObject('Twitch redemption', [
  _broadcaster,
  _twitchText('Reward ID', 'rewardId', required: true),
  _twitchText('Redemption ID', 'redemptionId', required: true),
  DartDataInputSchema(
    label: 'Status',
    key: 'status',
    kind: DartDataInputKind.enumeration,
    options: ['FULFILLED', 'CANCELED'],
    required: true,
    defaultValue: 'FULFILLED',
  ),
]);

final _moderationSchema = _twitchObject('Twitch moderation', [
  ..._identities,
  _twitchText('Viewer ID', 'viewerId', required: true),
  _twitchText('Reason', 'reason', multiline: true),
]);

final _timeoutSchema = _twitchObject('Twitch timeout', [
  ..._moderationSchema.fields,
  DartDataInputSchema(
    label: 'Duration (seconds)',
    key: 'duration',
    kind: DartDataInputKind.number,
    required: true,
    defaultValue: 600,
  ),
]);

final _redemptionTriggerSchema = _twitchObject('Twitch redemption trigger', [
  _twitchText('Reward Twitch ID', 'rewardId'),
]);

final _viewerGroupSchema = _twitchObject('Twitch viewer group', [
  _twitchText('Group resource ID', 'group', required: true),
  _twitchText('Viewer ID', 'viewer', required: true),
]);

final _clearViewerGroupSchema = _twitchObject('Twitch viewer group', [
  _twitchText('Group resource ID', 'group', required: true),
]);
