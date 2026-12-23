import '../../services/showrunner_data_service.dart';
import '../../services/plugin_event_hub.dart';
import '../../schema/json.dart';
import '../runtime/provider_event.dart';
import 'api_client.dart';
import 'contracts.dart';
import 'event_worker.dart';

final class KickEventSession {
  KickEventSession({
    required this.dataService,
    required this.eventHub,
    required this.onChanged,
    this.clientFactory,
  });
  final KickEventApi Function(ShowRunnerDataService)? clientFactory;
  KickEventApi? _kickClient;
  KickEventWorker? kick;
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
    await _stopKickOwned();
    final settings = await dataService.loadPluginSettings('kick');
    if (_disposed || generation != _generation) return;
    if (optional &&
        !['accessToken', 'publicWebhookUrl'].every(
          (key) =>
              settings[key] is String && (settings[key] as String).isNotEmpty,
        )) {
      return;
    }
    await _startKick(settings, generation);
  }

  Future<void> _startKick(JsonMap settings, int generation) async {
    if (_disposed || generation != _generation) return;
    final channelId = kickUserId(settings['broadcasterId'], 'broadcasterId');
    final client =
        clientFactory?.call(dataService) ??
        KickApiClient(dataService: dataService);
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
        if (_disposed || generation != _generation) {
          throw StateError('Kick listener is stopped.');
        }
        eventHub.emitProviderEvent(
          ProviderEventEnvelope(
            platform: ProviderPlatform.kick,
            eventType: event.type,
            occurredAt:
                DateTime.tryParse('${event.payload['createdAt']}') ??
                DateTime.now().toUtc(),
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

  Future<void> stop() async {
    _generation++;
    await _stopKickOwned();
    _notify();
  }
}
