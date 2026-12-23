import '../../runtime/expression.dart';
import '../../schema/data_input.dart';
import '../../persistence/resource_repository.dart';
import '../../schema/resource.dart';
import '../../services/plugin_event_hub.dart';
import 'resources.dart';
import '../registry/plugin_contract.dart';
import 'channel_points.dart';
import 'contracts.dart';
import 'operation_contracts.dart';
import 'package:showrunner_flutter/plugins/twitch/chat_trigger_filter.dart';

part 'actions/chat.dart';
part 'actions/moderation.dart';
part 'actions/stream.dart';
part 'actions/rewards.dart';
part 'actions/ads.dart';
part 'actions/lifecycle.dart';
part 'actions/channel_tools.dart';
part 'actions/schemas.dart';
part 'actions/triggers.dart';

typedef TwitchRequest =
    Future<RuntimeMap> Function(
      String method,
      String path,
      RuntimeMap query,
      RuntimeMap body,
    );

final class TwitchTransport {
  const TwitchTransport(this.request, {this.chatSender});

  factory TwitchTransport.withDefaults(
    TwitchRequest request, {
    String? broadcasterId,
    String? moderatorId,
    Future<RuntimeMap> Function(TwitchChatAccount account, RuntimeMap body)?
    chatSender,
  }) {
    RuntimeMap resolve(
      RuntimeMap fields, {
      bool marker = false,
      bool autoMod = false,
    }) => {
      for (final entry in fields.entries)
        entry.key: entry.value == null || '${entry.value}'.trim().isEmpty
            ? (switch (entry.key) {
                    'broadcaster_id' || 'from_broadcaster_id' => broadcasterId,
                    'moderator_id' || 'sender_id' || 'editor_id' => moderatorId,
                    'user_id' when marker => broadcasterId,
                    'user_id' when autoMod => moderatorId,
                    _ => null,
                  }) ??
                  entry.value
            : entry.value,
    };
    return TwitchTransport(
      (method, path, query, body) => request(
        method,
        path,
        resolve(query),
        resolve(
          body,
          marker: path == '/helix/streams/markers',
          autoMod: path == '/helix/moderation/automod/message',
        ),
      ),
      chatSender: chatSender,
    );
  }

  final TwitchRequest request;
  final Future<RuntimeMap> Function(TwitchChatAccount account, RuntimeMap body)?
  chatSender;

  Future<RuntimeMap> sendChat(TwitchChatAccount account, RuntimeMap body) {
    final sender = chatSender;
    if (sender != null) return sender(account, body);
    if (account == TwitchChatAccount.bot) {
      throw StateError('Connect a Twitch bot account before sending as bot.');
    }
    return request('POST', '/helix/chat/messages', {}, body);
  }
}

DartPluginManifest createTwitchPlugin(
  TwitchTransport transport, {
  DartPluginEventHub? eventHub,
  ResourceRepository? viewerGroupRepository,
}) {
  final chatActions = _twitchChatActions(transport);
  final moderationActions = _twitchModerationActions(
    transport,
    viewerGroupRepository,
  );
  final streamActions = _twitchStreamActions(transport);
  final rewardActions = _twitchRewardActions(transport);
  final adActions = _twitchAdActions(transport);
  return DartPluginManifest(
    id: PluginId('twitch'),
    name: 'Twitch',
    resources: twitchResourceContracts,
    states: const [
      StateSpec(
        id: StateId('connection'),
        displayName: 'Connection',
        initialValue: 'unconfigured',
      ),
      StateSpec(
        id: StateId('adSnoozeRefresh'),
        displayName: 'Ad Snooze Refresh',
      ),
      StateSpec(id: StateId('adSnoozes'), displayName: 'Ad Snoozes'),
      StateSpec(id: StateId('adTimer'), displayName: 'Ad Timer'),
      StateSpec(id: StateId('category'), displayName: 'Category'),
      StateSpec(id: StateId('followers'), displayName: 'Followers'),
      StateSpec(
        id: StateId('hypeTrainExists'),
        displayName: 'Hype Train Exists',
      ),
      StateSpec(id: StateId('hypeTrainGoal'), displayName: 'Hype Train Goal'),
      StateSpec(id: StateId('hypeTrainLevel'), displayName: 'Hype Train Level'),
      StateSpec(
        id: StateId('hypeTrainProgress'),
        displayName: 'Hype Train Progress',
      ),
      StateSpec(id: StateId('hypeTrainTotal'), displayName: 'Hype Train Total'),
      StateSpec(id: StateId('inAdBreak'), displayName: 'In Ad Break'),
      StateSpec(id: StateId('lastFollower'), displayName: 'Last Follower'),
      StateSpec(id: StateId('lastSubscriber'), displayName: 'Last Subscriber'),
      StateSpec(id: StateId('live'), displayName: 'Live'),
      StateSpec(id: StateId('nextAdDuration'), displayName: 'Next Ad Duration'),
      StateSpec(id: StateId('nextAdTimer'), displayName: 'Next Ad Timer'),
      StateSpec(id: StateId('pollId'), displayName: 'Poll ID'),
      StateSpec(id: StateId('pollTitle'), displayName: 'Poll Title'),
      StateSpec(
        id: StateId('predictionChoiceNames'),
        displayName: 'Prediction Choice Names',
      ),
      StateSpec(
        id: StateId('predictionChoiceTotals'),
        displayName: 'Prediction Choice Totals',
      ),
      StateSpec(
        id: StateId('predictionExists'),
        displayName: 'Prediction Exists',
      ),
      StateSpec(id: StateId('predictionId'), displayName: 'Prediction ID'),
      StateSpec(
        id: StateId('predictionTitle'),
        displayName: 'Prediction Title',
      ),
      StateSpec(
        id: StateId('predictionTotal'),
        displayName: 'Prediction Total',
      ),
      StateSpec(
        id: StateId('prerollFreeTime'),
        displayName: 'Preroll Free Time',
      ),
      StateSpec(id: StateId('raidTarget'), displayName: 'Raid Target'),
      StateSpec(id: StateId('raidTimer'), displayName: 'Raid Timer'),
      StateSpec(
        id: StateId('subscriberPoints'),
        displayName: 'Subscriber Points',
      ),
      StateSpec(id: StateId('subscribers'), displayName: 'Subscribers'),
      StateSpec(id: StateId('title'), displayName: 'Title'),
    ],
    settings: const [
      SettingSpec(id: SettingId('clientId'), displayName: 'Client ID'),
      SettingSpec(
        id: SettingId('clientSecret'),
        displayName: 'Client Secret',
        secret: true,
      ),
      SettingSpec(
        id: SettingId('accessToken'),
        displayName: 'Access Token',
        secret: true,
      ),
      SettingSpec(
        id: SettingId('broadcasterId'),
        displayName: 'Broadcaster ID',
      ),
      SettingSpec(id: SettingId('moderatorId'), displayName: 'Moderator ID'),
      SettingSpec(
        id: SettingId('refreshToken'),
        displayName: 'Refresh Token',
        secret: true,
      ),
    ],
    actions: [
      ..._twitchLifecycleActions(transport),
      ..._twitchChannelToolActions(transport),
      _twitchAction(adActions, 'createClip'),
      _twitchAction(streamActions, 'streamMarker'),
      _twitchAction(adActions, 'runAd'),
      _twitchAction(adActions, 'snoozeAds'),
      _twitchAction(streamActions, 'createPrediction'),
      _twitchAction(chatActions, 'chat'),
      _twitchAction(chatActions, 'annoucement'),
      _twitchAction(chatActions, 'announcement'),
      _twitchAction(chatActions, 'shoutout'),
      _twitchAction(streamActions, 'setStreamInfo'),
      _twitchAction(streamActions, 'createPoll'),
      _twitchAction(streamActions, 'startRaid'),
      _twitchAction(streamActions, 'cancelRaid'),
      _twitchAction(rewardActions, 'listChannelPointRewards'),
      _twitchAction(rewardActions, 'createChannelPointReward'),
      _twitchAction(rewardActions, 'updateChannelPointReward'),
      _twitchAction(rewardActions, 'deleteChannelPointReward'),
      _twitchAction(rewardActions, 'updateChannelPointRedemption'),
      _twitchAction(moderationActions, 'timeout'),
      _twitchAction(moderationActions, 'ban'),
      _twitchAction(moderationActions, 'unban'),
      _twitchAction(moderationActions, 'deleteMessage'),
      _twitchAction(moderationActions, 'addViewerToGroup'),
      _twitchAction(moderationActions, 'removeViewerFromGroup'),
      _twitchAction(moderationActions, 'clearViewerGroup'),
    ],
    triggers: [
      for (final eventId in const [
        'chat',
        'ban',
        'timeout',
        'adStarted',
        'adEnded',
        'adSchedule',
        'predictionStarted',
        'predictionProgress',
        'predictionLocked',
        'predictionSettled',
        'pollStarted',
        'pollProgress',
        'warningSent',
        'warningAcknowledged',
        'autoModMessageHeld',
        'autoModMessageUpdated',
        'autoModSettingsUpdated',
        'autoModTermsUpdated',
        'pollEnded',
        'subscription',
        'giftedSub',
        'follow',
        'redemption',
        'bits',
        'watchstreak',
        'raid',
        'raidOut',
        'raidStarted',
        'raidCanceled',
        'hypeTrainStarted',
        'hypeTrainLevelUp',
        'hypeTrainEnded',
        'firstTimeChat',
        'shoutoutSent',
        'shoutoutReceived',
        'beforeRaid',
        'walkon',
      ])
        _twitchTrigger(eventId, eventHub),
    ],
  );
}

DartActionContract _twitchAction(List<DartActionContract> actions, String id) =>
    actions.firstWhere((action) => action.actionId.value == id);

Stream<T> _twitchEventStream<T>(
  DartPluginEventHub? eventHub,
  String eventId,
  T Function(RuntimeMap) decode,
) => eventHub?.stream(eventId).map(decode) ?? const Stream.empty();

String _idValue(String? value, EvaluationContext context, String key) =>
    (value ?? context.contextState[key])?.toString() ?? '';

Future<Object?> _updateViewerGroup(
  ResourceRepository? repository,
  TwitchViewerGroupConfig config, {
  required bool add,
}) async {
  final resource = await _loadViewerGroup(repository, config.group);
  final viewer = config.viewer?.trim() ?? '';
  if (viewer.isEmpty) throw ArgumentError('viewer is required.');
  final userIds = {
    ...((resource.config['userIds'] as List?) ?? const []).map(
      (value) => value.toString(),
    ),
  };
  if (add) {
    userIds.add(viewer);
  } else {
    userIds.remove(viewer);
  }
  await repository!.save(
    ResourceData(
      id: resource.id,
      config: {...resource.config, 'userIds': userIds.toList()..sort()},
      state: resource.state,
    ),
  );
  return {
    'group': resource.id,
    'viewer': viewer,
    'present': userIds.contains(viewer),
  };
}

Future<Object?> _clearViewerGroup(
  ResourceRepository? repository,
  TwitchClearViewerGroupConfig config,
) async {
  final resource = await _loadViewerGroup(repository, config.group);
  await repository!.save(
    ResourceData(
      id: resource.id,
      config: {...resource.config, 'userIds': <String>[]},
      state: resource.state,
    ),
  );
  return {'group': resource.id, 'cleared': true};
}

Future<ResourceData> _loadViewerGroup(
  ResourceRepository? repository,
  Object? value,
) async {
  if (repository == null) {
    throw StateError('Twitch viewer group storage is not configured.');
  }
  final groupId = value is Map ? value['id']?.toString() : value?.toString();
  final normalized = groupId?.trim() ?? '';
  if (normalized.isEmpty ||
      normalized.contains('/') ||
      normalized.contains('\\')) {
    throw ArgumentError('A valid viewer group resource ID is required.');
  }
  final resource = await repository.load(normalized);
  if (resource == null) {
    throw StateError('Twitch viewer group not found: $normalized');
  }
  return resource;
}

bool _matchesRedemption(
  TwitchRedemptionTriggerConfig config,
  TwitchRedemptionEvent payload,
) {
  final rewardId = config.rewardId?.trim() ?? '';
  if (rewardId.isEmpty) return true;
  return rewardId == payload.rewardId?.trim();
}

dynamic _clipId(RuntimeMap response) {
  if (response['id'] != null) return response['id'];
  final data = response['data'];
  if (data is List && data.isNotEmpty && data.first is Map) {
    return (data.first as Map)['id'];
  }
  return null;
}

String _requiredValue(String? value, String key) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) throw ArgumentError('$key is required.');
  return text;
}

Future<RuntimeMap> _ban(
  TwitchTransport transport,
  TwitchModerationConfig config,
  EvaluationContext context, {
  num? duration,
}) {
  final body = <String, dynamic>{'user_id': config.viewerId ?? config.viewer};
  if (config.reason != null) body['reason'] = config.reason;
  if (duration != null) body['duration'] = duration;
  return transport.request(
    'POST',
    '/helix/moderation/bans',
    {
      'broadcaster_id': _idValue(
        config.broadcasterId,
        context,
        'broadcasterId',
      ),
      'moderator_id': _idValue(config.moderatorId, context, 'moderatorId'),
    },
    {'data': body},
  );
}
