import '../../services/showrunner_data_service.dart';
import '../../services/plugin_event_hub.dart';
import '../runtime/provider_operation_policy.dart';
import 'connection_factory.dart';
import 'event_worker.dart';
import 'first_chat_listener.dart';
import 'account_runtime.dart';

final class TwitchEventSession {
  TwitchEventSession({
    required this.dataService,
    required this.eventHub,
    required this.onChanged,
    this.twitchRequestFactory,
    this.twitchSocketFactory = connectEventSubSocket,
    this.twitchChatConnector = connectTwitchChat,
  });
  final TwitchRuntimeRequestFactory? twitchRequestFactory;
  final EventSubSocketFactory twitchSocketFactory;
  final TwitchChatConnector twitchChatConnector;
  TwitchFirstChatListener? _firstChat;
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

  /// Why first-time chat messages are unavailable, if they are.
  Object? get firstChatError => _firstChat?.lastError;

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
    late final TwitchFirstChatListener firstChat;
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
      onStatusChanged: () {
        if (twitch?.isRunning == true) firstChat.start();
        _notify();
      },
    );
    firstChat = TwitchFirstChatListener(
      accessToken: token,
      loadLogin: () => _loadLogin(worker),
      onFirstMessage: worker.emitFirstTimeChat,
      connect: twitchChatConnector,
      onStatusChanged: _notify,
    );
    _firstChat = firstChat;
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

  Future<String> _loadLogin(TwitchEventSubWorker worker) async {
    final response = await worker.request('GET', '/helix/users', {
      'id': worker.broadcasterId,
    }, {});
    if (response['data'] case [{'login': final String login}, ...]) {
      return login;
    }
    throw StateError('Twitch did not return the channel login.');
  }

  Future<void> _stopTwitchOwned() async {
    final firstChat = _firstChat;
    _firstChat = null;
    final channel = twitch;
    final bot = botWhispers;
    final scopes = [_twitchScope, _botScope];
    twitch = null;
    botWhispers = null;
    _twitchScope = null;
    _botScope = null;
    await Future.wait<void>([
      if (firstChat != null) firstChat.stop(),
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
