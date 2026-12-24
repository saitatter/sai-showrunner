import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../schema/json.dart';
import '../../services/plugin_event_hub.dart';
import '../twitch/connection_factory.dart';
import '../youtube/connection_factory.dart';
import '../kick/api_client.dart';
import '../kick/event_worker.dart';
import 'provider_event.dart';
import '../twitch/event_worker.dart';
import '../youtube/event_worker.dart';
import '../../services/showrunner_data_service.dart';
import 'provider_worker_status.dart';

export '../twitch/event_worker.dart';
export '../youtube/event_worker.dart';
export 'provider_worker_status.dart';

import '../twitch/event_session.dart';
import '../twitch/first_chat_listener.dart';
import '../youtube/event_session.dart';
import '../kick/event_session.dart';

final class ProviderEventRuntime extends ChangeNotifier {
  ProviderEventRuntime({
    required this.dataService,
    required this.eventHub,
    TwitchRuntimeRequestFactory? twitchRequestFactory,
    YouTubeRuntimeRequestFactory? youtubeRequestFactory,
    EventSubSocketFactory twitchSocketFactory = connectEventSubSocket,
    TwitchChatConnector twitchChatConnector = connectTwitchChat,
    KickEventApi Function(ShowRunnerDataService)? kickClientFactory,
  }) {
    twitchSession = TwitchEventSession(
      dataService: dataService,
      eventHub: eventHub,
      onChanged: _notify,
      twitchRequestFactory: twitchRequestFactory,
      twitchSocketFactory: twitchSocketFactory,
      twitchChatConnector: twitchChatConnector,
    );
    youtubeSession = YouTubeEventSession(
      dataService: dataService,
      eventHub: eventHub,
      onChanged: _notify,
      youtubeRequestFactory: youtubeRequestFactory,
    );
    kickSession = KickEventSession(
      dataService: dataService,
      eventHub: eventHub,
      onChanged: _notify,
      clientFactory: kickClientFactory,
    );
  }
  final ShowRunnerDataService dataService;
  final DartPluginEventHub eventHub;
  late final TwitchEventSession twitchSession;
  late final YouTubeEventSession youtubeSession;
  late final KickEventSession kickSession;
  final Map<String, List<JsonMap>> _activeProfileTriggerSets = {};
  final _connectionErrors = <ProviderPlatform, Object>{};
  Map<ProviderPlatform, Object> get connectionErrors =>
      Map.unmodifiable(_connectionErrors);
  bool _disposed = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _requireOpen() {
    if (_disposed) throw StateError('Provider runtime is disposed.');
  }

  TwitchEventSubWorker? get twitch => twitchSession.twitch;
  set twitch(TwitchEventSubWorker? worker) => twitchSession.twitch = worker;
  TwitchEventSubWorker? get botWhispers => twitchSession.botWhispers;
  YouTubeLiveChatWorker? get youtube => youtubeSession.youtube;
  set youtube(YouTubeLiveChatWorker? worker) => youtubeSession.youtube = worker;
  KickEventWorker? get kick => kickSession.kick;
  bool get twitchRunning => twitch?.isRunning == true;
  bool get youtubeRunning => youtube?.isRunning == true;
  bool get youtubeChatRunning => youtubeRunning;
  Object? get twitchLastError => twitch?.lastError;
  Object? get youtubeLastError => youtube?.lastError;
  int get twitchReconnectAttempts => twitch?.reconnectAttempts ?? 0;
  List<String> get twitchSubscriptionErrors => [
    ...?twitch?.subscriptionErrors,
    if (twitchSession.firstChatError case final error?)
      'First-time chat messages: $error',
  ];
  int get youtubeFailureCount => youtube?.failureCount ?? 0;
  Map<String, dynamic>? get youtubeBroadcast => youtubeSession.broadcast;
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
  ProviderWorkerState get kickState => switch (kick?.state) {
    'connecting' => ProviderWorkerState.starting,
    'listening' => ProviderWorkerState.running,
    'error' => ProviderWorkerState.error,
    _ =>
      _connectionErrors.containsKey(ProviderPlatform.kick)
          ? ProviderWorkerState.error
          : ProviderWorkerState.stopped,
  };
  Future<Map<String, dynamic>> discoverYouTubeBroadcast() =>
      youtubeSession.discoverYouTubeBroadcast();
  void simulateYouTubeChatMessage({
    String author = 'Simulated Viewer',
    String message = '!hello chat',
  }) => youtubeSession.simulateYouTubeChatMessage(
    author: author,
    message: message,
  );
  Future<void> _manualStart(
    ProviderPlatform platform,
    Future<void> Function() start,
  ) async {
    _requireOpen();
    _connectionErrors.remove(platform);
    await start();
  }

  Future<void> startTwitch() =>
      _manualStart(ProviderPlatform.twitch, () => twitchSession.start());
  Future<void> startYouTubeChat({String? liveChatId}) => _manualStart(
    ProviderPlatform.youtube,
    () => youtubeSession.start(liveChatId: liveChatId),
  );
  Future<void> startKickChat() =>
      _manualStart(ProviderPlatform.kick, () => kickSession.start());
  Future<void> stopTwitch() async {
    _connectionErrors.remove(ProviderPlatform.twitch);
    await twitchSession.stop();
    _notify();
  }

  Future<void> stopYouTubeChat() async {
    _connectionErrors.remove(ProviderPlatform.youtube);
    await youtubeSession.stop();
    _notify();
  }

  Future<void> stopKickChat() async {
    _connectionErrors.remove(ProviderPlatform.kick);
    await kickSession.stop();
    _notify();
  }

  Future<void> _startConnection(
    ProviderPlatform platform,
    Future<void> Function() start,
    int Function() generation,
  ) async {
    _connectionErrors.remove(platform);
    final starting = start();
    final expected = generation();
    try {
      await starting;
    } catch (error) {
      if (!_disposed && generation() == expected) {
        _connectionErrors[platform] = error;
      }
    }
    if (!_disposed && generation() == expected) _notify();
  }

  Future<void> start() async {
    _requireOpen();
    await Future.wait([
      _startConnection(
        ProviderPlatform.twitch,
        () => twitchSession.start(optional: true),
        () => twitchSession.generation,
      ),
      _startConnection(
        ProviderPlatform.youtube,
        () => youtubeSession.start(optional: true),
        () => youtubeSession.generation,
      ),
      _startConnection(
        ProviderPlatform.kick,
        () => kickSession.start(optional: true),
        () => kickSession.generation,
      ),
    ]);
  }

  Future<void> stop() async {
    _connectionErrors.clear();
    await Future.wait([
      twitchSession.stop(),
      youtubeSession.stop(resetSelection: true),
      kickSession.stop(),
    ]);
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    twitchSession.dispose();
    youtubeSession.dispose();
    kickSession.dispose();
    super.dispose();
  }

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
}
