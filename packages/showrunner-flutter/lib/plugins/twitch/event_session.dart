import '../../services/showrunner_data_service.dart';
import '../../services/plugin_event_hub.dart';
import '../runtime/provider_operation_policy.dart';
import 'connection_factory.dart';
import 'event_worker.dart';
import 'account_runtime.dart';

final class TwitchEventSession {
  TwitchEventSession({
    required this.dataService,
    required this.eventHub,
    required this.onChanged,
    this.twitchRequestFactory,
    this.twitchSocketFactory = connectEventSubSocket,
  });
  final TwitchRuntimeRequestFactory? twitchRequestFactory;
  final EventSubSocketFactory twitchSocketFactory;
  ProviderOperationScope? _twitchScope;
  ProviderOperationScope? _botScope;
  TwitchEventSubWorker? twitch;
  TwitchEventSubWorker? botWhispers;
  bool _currentTwitch(int generation) =>
      !_disposed && generation == _generation;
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

  Future<void> start({bool optional = false}) async {
    _requireOpen();
    final generation = ++_generation;
    await _stopTwitchOwned();
    if (!_currentTwitch(generation)) return;
    final settings = await loadTwitchChannelSettings(dataService);
    if (!_currentTwitch(generation)) return;
    if (optional &&
        !['accessToken', 'clientId', 'broadcasterId'].every(
          (key) =>
              settings[key] is String && (settings[key] as String).isNotEmpty,
        )) {
      return;
    }
    await _startTwitch(settings, generation, retryConnection: optional);
  }

  Future<void> _startTwitch(
    Map<String, dynamic> settings,
    int generation, {
    required bool retryConnection,
  }) async {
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
      await worker.start(retryConnection: retryConnection);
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
        await botWorker.start(retryConnection: retryConnection);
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

  Future<void> stop() async {
    _generation++;
    await _stopTwitchOwned();
    _notify();
  }
}
