import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../schema/json.dart';
import '../../services/plugin_event_hub.dart';
import '../twitch/connection_factory.dart';
import '../youtube/connection_factory.dart';
import '../youtube/bootstrap.dart' show createAuthenticatedYouTubeRequest;
import '../kick/api_client.dart';
import '../kick/contracts.dart';
import '../kick/event_worker.dart';
import 'provider_operation_policy.dart';
import 'provider_event.dart';
import '../twitch/event_worker.dart';
import '../twitch/account_runtime.dart';
import '../youtube/event_worker.dart';
import '../youtube/actions.dart';
import '../../services/showrunner_data_service.dart';
import 'provider_worker_status.dart';

export '../twitch/event_worker.dart';
export '../youtube/event_worker.dart';
export 'provider_worker_status.dart';

final class ProviderEventRuntime extends ChangeNotifier {
  ProviderEventRuntime({
    required this.dataService,
    required this.eventHub,
    this.twitchRequestFactory,
    this.youtubeRequestFactory,
    this.twitchSocketFactory = connectEventSubSocket,
  });

  final TwitchRuntimeRequestFactory? twitchRequestFactory;
  final YouTubeRuntimeRequestFactory? youtubeRequestFactory;
  final EventSubSocketFactory twitchSocketFactory;
  ProviderOperationScope? _twitchScope;
  ProviderOperationScope? _botScope;
  ProviderOperationScope? _youtubeScope;
  Future<YouTubeRequest?>? _resolvingYouTube;
  int _twitchGeneration = 0;
  int _youtubeGeneration = 0;
  int _kickGeneration = 0;
  KickApiClient? _kickClient;
  KickEventWorker? kick;

  ProviderWorkerState get kickState => switch (kick?.state) {
    'connecting' => ProviderWorkerState.starting,
    'listening' => ProviderWorkerState.running,
    'error' => ProviderWorkerState.error,
    _ =>
      _connectionErrors.containsKey(ProviderPlatform.kick)
          ? ProviderWorkerState.error
          : ProviderWorkerState.stopped,
  };
  final _connectionErrors = <ProviderPlatform, Object>{};
  Map<ProviderPlatform, Object> get connectionErrors =>
      Map.unmodifiable(_connectionErrors);

  Future<void> _startConnection(
    ProviderPlatform platform,
    Future<void> Function() start,
    bool Function() isCurrent,
  ) async {
    _connectionErrors.remove(platform);
    try {
      await start();
    } catch (error) {
      if (isCurrent()) _connectionErrors[platform] = error;
    }
    if (isCurrent()) _notify();
  }

  bool _disposed = false;

  bool _currentTwitch(int generation) =>
      !_disposed && generation == _twitchGeneration;
  bool _currentYouTube(int generation) =>
      !_disposed && generation == _youtubeGeneration;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _requireOpen() {
    if (_disposed) throw StateError('Provider runtime is disposed.');
  }

  void _requireYouTube(int generation) {
    if (!_currentYouTube(generation)) {
      throw StateError('YouTube operation was cancelled.');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _twitchGeneration++;
    _youtubeGeneration++;
    _kickGeneration++;
    super.dispose();
  }

  final ShowRunnerDataService dataService;
  final DartPluginEventHub eventHub;
  final Map<String, List<JsonMap>> _activeProfileTriggerSets = {};
  TwitchEventSubWorker? twitch;
  TwitchEventSubWorker? botWhispers;
  YouTubeLiveChatWorker? youtube;
  YouTubeRequest? _youtubeRequest;
  String? _youtubeLiveChatId;
  Map<String, dynamic>? _youtubeBroadcast;

  bool get twitchRunning => twitch?.isRunning == true;
  bool get youtubeRunning => youtube?.isRunning == true;

  bool get youtubeChatRunning => youtube?.isRunning == true;

  Object? get youtubeLastError => youtube?.lastError;
  ProviderWorkerState get twitchState =>
      twitch?.state ??
      (_connectionErrors.containsKey(ProviderPlatform.twitch)
          ? ProviderWorkerState.error
          : ProviderWorkerState.stopped);
  ProviderWorkerState get youtubeState =>
      youtube?.state ??
      (_connectionErrors.containsKey(ProviderPlatform.youtube)
          ? ProviderWorkerState.error
          : ProviderWorkerState.stopped);
  Object? get twitchLastError => twitch?.lastError;
  int get twitchReconnectAttempts => twitch?.reconnectAttempts ?? 0;
  List<String> get twitchSubscriptionErrors =>
      twitch?.subscriptionErrors ?? const [];
  int get youtubeFailureCount => youtube?.failureCount ?? 0;

  Map<String, dynamic>? get youtubeBroadcast => _youtubeBroadcast;

  Iterable<JsonMap> get activeProfileTriggers sync* {
    for (final triggers in _activeProfileTriggerSets.values) {
      for (final trigger in triggers) {
        yield Map<String, dynamic>.from(trigger);
      }
    }
  }

  void updateProfileActivity(
    String profileId, {
    required bool active,
    Iterable<JsonMap> triggers = const [],
  }) {
    if (active) {
      _activeProfileTriggerSets[profileId] = triggers
          .map((trigger) => Map<String, dynamic>.from(trigger))
          .toList();
    } else {
      _activeProfileTriggerSets.remove(profileId);
    }
    _notify();
  }

  Future<Map<String, dynamic>> discoverYouTubeBroadcast() async {
    _requireOpen();
    final generation = _youtubeGeneration;
    final request = await _resolveYouTubeRequest(generation);
    _requireYouTube(generation);
    if (request == null) {
      throw StateError(
        'YouTube access token is required for broadcast discovery.',
      );
    }
    final response = await request('GET', '/youtube/v3/liveBroadcasts', {
      'part': 'snippet',
      'broadcastStatus': 'active',
      'maxResults': '1',
    }, null);
    _requireYouTube(generation);
    final items = response['items'];
    final item = items is List && items.isNotEmpty && items.first is Map
        ? Map<String, dynamic>.from(items.first as Map)
        : null;
    final snippet = item?['snippet'] is Map
        ? Map<String, dynamic>.from(item!['snippet'] as Map)
        : const <String, dynamic>{};
    var broadcastId = item?['id']?.toString();
    var title = snippet['title']?.toString();
    var liveChatId = snippet['liveChatId']?.toString();
    if (liveChatId == null || liveChatId.isEmpty) {
      final search = await request('GET', '/youtube/v3/search', {
        'part': 'snippet',
        'forMine': 'true',
        'type': 'video',
        'eventType': 'live',
        'maxResults': '5',
      }, null);
      _requireYouTube(generation);
      final searchItems = search['items'];
      final videoIds = searchItems is List
          ? searchItems
                .whereType<Map>()
                .map((value) => (value['id'] as Map?)?['videoId']?.toString())
                .whereType<String>()
                .toList()
          : <String>[];
      if (videoIds.isNotEmpty) {
        final videos = await request('GET', '/youtube/v3/videos', {
          'part': 'snippet,liveStreamingDetails',
          'id': videoIds.join(','),
        }, null);
        _requireYouTube(generation);
        final videoItems = videos['items'];
        final video =
            videoItems is List &&
                videoItems.isNotEmpty &&
                videoItems.first is Map
            ? Map<String, dynamic>.from(videoItems.first as Map)
            : null;
        final streaming = video?['liveStreamingDetails'] as Map?;
        broadcastId = video?['id']?.toString() ?? broadcastId;
        title = (video?['snippet'] as Map?)?['title']?.toString() ?? title;
        liveChatId = streaming?['activeLiveChatId']?.toString();
      }
    }
    _youtubeBroadcast = broadcastId == null
        ? null
        : {
            'id': broadcastId,
            'title': title,
            'status': liveChatId == null ? 'unknown' : 'live',
            'liveChatId': liveChatId,
          };
    _notify();
    return _youtubeBroadcast ?? <String, dynamic>{};
  }

  void simulateYouTubeChatMessage({
    String author = 'Simulated Viewer',
    String message = '!hello chat',
  }) {
    _requireOpen();
    final now = DateTime.now().toUtc();
    final id = 'simulated-${now.microsecondsSinceEpoch}';
    eventHub.emitProviderEvent(
      ProviderEventEnvelope(
        platform: ProviderPlatform.youtube,
        eventType: 'chatMessage',
        occurredAt: now,
        providerEventId: id,
        channelId: _youtubeLiveChatId,
        payload: {
          'id': id,
          'snippet': {
            'type': 'textMessageEvent',
            'displayMessage': message,
            'publishedAt': DateTime.now().toUtc().toIso8601String(),
          },
          'authorDetails': {
            'displayName': author,
            'isChatModerator': false,
            'isChatOwner': false,
          },
        },
      ),
    );
  }

  Future<YouTubeRequest?> _resolveYouTubeRequest(int generation) async {
    _requireYouTube(generation);
    if (_youtubeRequest != null) return _youtubeRequest;
    if (_resolvingYouTube != null) return _resolvingYouTube;
    final resolving = _loadYouTubeRequest(generation);
    _resolvingYouTube = resolving;
    try {
      return await resolving;
    } finally {
      if (identical(_resolvingYouTube, resolving)) _resolvingYouTube = null;
    }
  }

  Future<YouTubeRequest?> _loadYouTubeRequest(int generation) async {
    final settings = await dataService.loadPluginSettings('youtube');
    _requireYouTube(generation);
    final accessToken = settings['accessToken'] as String?;
    if (accessToken?.isNotEmpty != true) return null;
    final scope = ProviderOperationScope();
    _youtubeScope = scope;
    _youtubeRequest =
        youtubeRequestFactory?.call(accessToken: accessToken!, scope: scope) ??
        createAuthenticatedYouTubeRequest(dataService, scope);
    return _youtubeRequest;
  }

  Future<void> startYouTubeChat({String? liveChatId}) async {
    _requireOpen();
    _connectionErrors.remove(ProviderPlatform.youtube);
    final generation = ++_youtubeGeneration;
    await _stopYouTubeOwned();
    if (!_currentYouTube(generation)) return;
    final settings = await dataService.loadPluginSettings('youtube');
    if (!_currentYouTube(generation)) return;
    final resolvedId =
        liveChatId ?? _youtubeLiveChatId ?? settings['liveChatId'] as String?;
    YouTubeRequest? request;
    try {
      request = await _resolveYouTubeRequest(generation);
    } catch (_) {
      if (!_currentYouTube(generation)) return;
      rethrow;
    }
    if (!_currentYouTube(generation)) return;
    if (request == null || resolvedId == null || resolvedId.isEmpty) {
      throw StateError('YouTube access token and live chat ID are required.');
    }
    youtube = YouTubeLiveChatWorker(
      request: request,
      eventHub: eventHub,
      liveChatId: resolvedId,
      onStatusChanged: _notify,
    );
    youtube!.start();
    _youtubeLiveChatId = resolvedId;
    _notify();
  }

  Future<void> _stopYouTubeOwned() async {
    final worker = youtube;
    final scope = _youtubeScope;
    youtube = null;
    _youtubeScope = null;
    _youtubeRequest = null;
    _resolvingYouTube = null;
    final stopping = worker?.stop();
    await scope?.close();
    await stopping;
  }

  Future<void> stopYouTubeChat() async {
    _connectionErrors.remove(ProviderPlatform.youtube);
    _youtubeGeneration++;
    await _stopYouTubeOwned();
    _notify();
  }

  Future<void> startTwitch() async {
    _requireOpen();
    _connectionErrors.remove(ProviderPlatform.twitch);
    final generation = ++_twitchGeneration;
    await _stopTwitchOwned();
    if (!_currentTwitch(generation)) return;
    final settings = await loadTwitchChannelSettings(dataService);
    if (!_currentTwitch(generation)) return;
    await _startTwitch(settings, generation);
  }

  Future<void> _startTwitch(
    Map<String, dynamic> settings,
    int generation,
  ) async {
    final token = settings['accessToken'] as String?;
    final clientId = settings['clientId'] as String?;
    final broadcasterId = settings['broadcasterId'] as String?;
    if (token?.isNotEmpty != true ||
        clientId?.isNotEmpty != true ||
        broadcasterId?.isNotEmpty != true) {
      throw StateError(
        'Twitch access token, client ID, and broadcaster ID are required.',
      );
    }
    final scope = ProviderOperationScope();
    _twitchScope = scope;
    final worker = TwitchEventSubWorker(
      accessToken: token!,
      clientId: clientId!,
      broadcasterId: broadcasterId!,
      request:
          twitchRequestFactory?.call(
            accessToken: token,
            clientId: clientId,
            scope: scope,
          ) ??
          createAuthenticatedTwitchRequest(dataService, scope),
      socketFactory: twitchSocketFactory,
      eventHub: eventHub,
      onStatusChanged: _notify,
    );
    twitch = worker;
    try {
      await worker.start();
      if (!_currentTwitch(generation)) return;
      final bot = await TwitchAccountAuthService(
        dataService: dataService,
      ).loadAccount('bot');
      if (!_currentTwitch(generation)) return;
      final botToken = bot?.config['accessToken']?.toString() ?? '';
      final botId = bot?.config['twitchId']?.toString() ?? '';
      if (botToken.isNotEmpty && botId.isNotEmpty && botId != broadcasterId) {
        final botScope = ProviderOperationScope();
        _botScope = botScope;
        final botWorker = TwitchEventSubWorker(
          accessToken: botToken,
          clientId: clientId,
          broadcasterId: botId,
          request: (twitchRequestFactory ?? createTwitchRuntimeRequest)(
            accessToken: botToken,
            clientId: clientId,
            scope: botScope,
          ),
          socketFactory: twitchSocketFactory,
          eventHub: eventHub,
          onStatusChanged: _notify,
          subscriptions: [
            TwitchEventSubSubscription(
              type: 'user.whisper.message',
              version: '1',
              condition: {'user_id': botId},
            ),
          ],
        );
        botWhispers = botWorker;
        await botWorker.start();
      }
    } catch (_) {
      if (!_currentTwitch(generation)) return;
      rethrow;
    }
    if (_currentTwitch(generation)) _notify();
  }

  Future<void> _stopTwitchOwned() async {
    final channel = twitch;
    final bot = botWhispers;
    final scopes = [_twitchScope, _botScope];
    twitch = null;
    botWhispers = null;
    _twitchScope = null;
    _botScope = null;
    await Future.wait<void>([
      if (channel != null) channel.stop(),
      if (bot != null) bot.stop(),
      for (final scope in scopes)
        if (scope != null) scope.close(),
    ]);
  }

  Future<void> stopTwitch() async {
    _connectionErrors.remove(ProviderPlatform.twitch);
    _twitchGeneration++;
    await _stopTwitchOwned();
    _notify();
  }

  Future<void> start() async {
    _requireOpen();
    final twitchGeneration = ++_twitchGeneration;
    final youtubeGeneration = ++_youtubeGeneration;
    final kickGeneration = ++_kickGeneration;
    await Future.wait([
      _stopTwitchOwned(),
      _stopYouTubeOwned(),
      _stopKickOwned(),
    ]);
    final twitchSettings = await loadTwitchChannelSettings(dataService);
    final youtubeSettings = await dataService.loadPluginSettings('youtube');
    final kickSettings = await dataService.loadPluginSettings('kick');
    if (_currentTwitch(twitchGeneration) &&
        (twitchSettings['accessToken'] as String?)?.isNotEmpty == true &&
        (twitchSettings['clientId'] as String?)?.isNotEmpty == true &&
        (twitchSettings['broadcasterId'] as String?)?.isNotEmpty == true) {
      await _startConnection(
        ProviderPlatform.twitch,
        () => _startTwitch(twitchSettings, twitchGeneration),
        () => _currentTwitch(twitchGeneration),
      );
    }
    if (_currentYouTube(youtubeGeneration) &&
        (youtubeSettings['accessToken'] as String?)?.isNotEmpty == true &&
        (youtubeSettings['liveChatId'] as String?)?.isNotEmpty == true) {
      await _startConnection(
        ProviderPlatform.youtube,
        () => startYouTubeChat(
          liveChatId: youtubeSettings['liveChatId'] as String,
        ),
        () => _currentYouTube(youtubeGeneration + 1),
      );
    }
    if (!_disposed &&
        kickGeneration == _kickGeneration &&
        kickSettings['accessToken'] is String &&
        (kickSettings['accessToken'] as String).isNotEmpty &&
        kickSettings['publicWebhookUrl'] is String &&
        (kickSettings['publicWebhookUrl'] as String).isNotEmpty) {
      await _startConnection(
        ProviderPlatform.kick,
        () => _startKick(kickSettings, kickGeneration),
        () => !_disposed && kickGeneration == _kickGeneration,
      );
    }
  }

  Future<void> startKickChat() async {
    _requireOpen();
    _connectionErrors.remove(ProviderPlatform.kick);
    final generation = ++_kickGeneration;
    await _stopKickOwned();
    final settings = await dataService.loadPluginSettings('kick');
    if (_disposed || generation != _kickGeneration) return;
    await _startKick(settings, generation);
  }

  Future<void> _startKick(JsonMap settings, int generation) async {
    if (_disposed || generation != _kickGeneration) return;
    final channelId = kickUserId(settings['broadcasterId'], 'broadcasterId');
    final client = KickApiClient(dataService: dataService);
    _kickClient = client;
    final rawPort = settings['webhookPort'] ?? 53544;
    if (rawPort is! int || rawPort < 1 || rawPort > 65535) {
      await client.close();
      _kickClient = null;
      throw const FormatException(
        'Kick webhookPort must be between 1 and 65535.',
      );
    }
    final worker = KickEventWorker(
      request: client.request,
      loadPublicKey: client.loadPublicKey,
      broadcasterId: channelId,
      publicWebhookUrl: settings['publicWebhookUrl'] is String
          ? settings['publicWebhookUrl'] as String
          : '',
      port: rawPort,
      onStateChanged: _notify,
      onEvent: (event) {
        if (_disposed || generation != _kickGeneration) {
          throw StateError('Kick listener is stopped.');
        }
        eventHub.emitProviderEvent(
          ProviderEventEnvelope(
            platform: ProviderPlatform.kick,
            eventType: event.type,
            occurredAt: DateTime.parse(event.payload['createdAt'] as String),
            providerEventId: event.payload['messageId'] as String?,
            channelId: event.broadcasterId.toString(),
            payload: event.payload,
          ),
        );
      },
    );
    kick = worker;
    try {
      await worker.start();
    } catch (_) {
      await client.close();
      rethrow;
    } finally {
      _notify();
    }
  }

  Future<void> _stopKickOwned() async {
    final worker = kick;
    final client = _kickClient;
    kick = null;
    _kickClient = null;
    try {
      await worker?.stop();
    } finally {
      await client?.close();
    }
  }

  Future<void> stopKickChat() async {
    _connectionErrors.remove(ProviderPlatform.kick);
    _kickGeneration++;
    await _stopKickOwned();
    _notify();
  }

  Future<void> stop() async {
    _connectionErrors.clear();
    // Invalidate all generations before a platform can finish I/O.
    _twitchGeneration++;
    _youtubeGeneration++;
    _kickGeneration++;
    final stopping = [
      _stopTwitchOwned(),
      _stopYouTubeOwned(),
      _stopKickOwned(),
    ];
    _youtubeLiveChatId = null;
    await Future.wait(stopping);
    _notify();
  }
}
