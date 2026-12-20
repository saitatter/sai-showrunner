import 'dart:async';
import '../../services/showrunner_data_service.dart';
import '../../services/plugin_event_hub.dart';
import '../runtime/provider_operation_policy.dart';
import '../runtime/provider_event.dart';
import 'connection_factory.dart';
import 'bootstrap.dart' show createAuthenticatedYouTubeRequest;
import 'event_worker.dart';
import 'actions.dart';

final class YouTubeEventSession {
  YouTubeEventSession({
    required this.dataService,
    required this.eventHub,
    required this.onChanged,
    this.youtubeRequestFactory,
  });
  final YouTubeRuntimeRequestFactory? youtubeRequestFactory;
  ProviderOperationScope? _youtubeScope;
  Future<YouTubeRequest?>? _resolvingYouTube;
  YouTubeLiveChatWorker? youtube;
  YouTubeRequest? _youtubeRequest;
  String? _youtubeLiveChatId;
  Map<String, dynamic>? _youtubeBroadcast;
  Map<String, dynamic>? get broadcast => _youtubeBroadcast;
  bool _currentYouTube(int generation) =>
      !_disposed && generation == _generation;
  void _requireYouTube(int generation) {
    if (!_currentYouTube(generation)) {
      throw StateError('YouTube operation was cancelled.');
    }
  }

  bool _disposed = false;
  int _generation = 0;
  int get generation => _generation;
  final ShowRunnerDataService dataService;
  final DartPluginEventHub eventHub;
  final void Function() onChanged;
  void _notify() {
    if (!_disposed) onChanged();
  }

  void _requireOpen() {
    if (_disposed) throw StateError('Provider session is disposed.');
  }

  void dispose() {
    _disposed = true;
    _generation++;
  }

  Future<Map<String, dynamic>> discoverYouTubeBroadcast() async {
    _requireOpen();
    final generation = _generation;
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

  Future<void> start({String? liveChatId, bool optional = false}) async {
    _requireOpen();
    final generation = ++_generation;
    await _stopYouTubeOwned();
    if (!_currentYouTube(generation)) return;
    final settings = await dataService.loadPluginSettings('youtube');
    if (!_currentYouTube(generation)) return;
    if (optional &&
        !['accessToken', 'liveChatId'].every(
          (key) =>
              settings[key] is String && (settings[key] as String).isNotEmpty,
        )) {
      return;
    }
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

  Future<void> stop({bool resetSelection = false}) async {
    _generation++;
    if (resetSelection) _youtubeLiveChatId = null;
    await _stopYouTubeOwned();
    _notify();
  }
}
