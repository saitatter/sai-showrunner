import 'dart:async';

import '../../persistence/plugin_data_store.dart';
import '../../runtime/expression.dart';
import '../../schema/data_input.dart';
import '../registry/plugin_contract.dart';
import '../registry/plugin_health.dart';
import '../registry/plugin_host_context.dart';
import '../registry/plugin_module.dart';
import 'external_plugin_protocol.dart';

/// Host-side proxy that bridges an isolated out-of-process ADR-003 plugin into
/// [DartPluginRegistry] without loading third-party code into the desktop process.
final class ExternalPluginProxyModule implements DartPluginModule {
  ExternalPluginProxyModule({
    required this.externalManifest,
    required this.transport,
    this.requestTimeout = const Duration(seconds: 15),
  });

  final ExternalPluginManifest externalManifest;
  final ExternalPluginTransport transport;
  final Duration requestTimeout;

  ScopedPluginDataStore? _scopedStorage;
  bool _started = false;
  bool _closed = false;

  @override
  DartPluginManifest get manifest => DartPluginManifest(
    id: externalManifest.pluginId,
    name: externalManifest.displayName,
    actions: [
      for (final action in externalManifest.actions)
        ActionSpec<RuntimeMap, RuntimeMap>(
          pluginId: externalManifest.pluginId,
          actionId: ActionId(action.id),
          displayName: action.displayName,
          configSchema: DartDataInputSchema(
            label: action.displayName,
            kind: DartDataInputKind.object,
            fields: action.configFields,
          ),
          invoke: (config, context) => _invokeRemoteAction(action.id, config),
        ),
    ],
    triggers: [
      for (final trigger in externalManifest.triggers)
        TriggerSpec<RuntimeMap, RuntimeMap>(
          pluginId: externalManifest.pluginId,
          triggerId: TriggerId(trigger.id),
          displayName: trigger.displayName,
          listen: () => transport.triggerEvents
              .where((event) => event.triggerId == trigger.id)
              .map((event) => event.payload),
        ),
    ],
  );

  @override
  Future<void> initialize(DartPluginHostContext context) async {
    final store = context.service<PluginDataStore>('pluginDataStore');
    if (store != null) {
      _scopedStorage = store.forPlugin(externalManifest.pluginId);
    }
    transport.onHostRequest(_handleHostRequest);
  }

  @override
  Future<void> start() async {
    if (_closed) throw StateError('External plugin proxy is closed.');
    await transport.request('plugin.start', const {}, timeout: requestTimeout);
    _started = true;
  }

  @override
  Future<void> stop() async {
    if (_closed) return;
    _closed = true;
    try {
      if (_started) {
        await transport.request(
          'plugin.shutdown',
          const {},
          timeout: const Duration(seconds: 5),
        );
      }
    } catch (_) {
      // Transport teardown still proceeds if the remote process already exited.
    } finally {
      _started = false;
      await transport.close();
    }
  }

  @override
  Future<DartPluginHealth> checkHealth() async {
    if (_closed || !_started) {
      return const DartPluginHealth.notConfigured();
    }
    try {
      final reply = await transport.request(
        'plugin.health',
        const {},
        timeout: const Duration(seconds: 5),
      );
      if (reply['healthy'] == true) {
        return const DartPluginHealth.ready();
      }
      return DartPluginHealth(
        status: DartPluginHealthStatus.error,
        message: '${reply['message'] ?? 'External plugin reported unhealthy.'}',
      );
    } on Object catch (error) {
      return DartPluginHealth(
        status: DartPluginHealthStatus.error,
        message: 'External plugin health failed.',
        error: error,
      );
    }
  }

  Future<RuntimeMap> _invokeRemoteAction(
    String actionId,
    RuntimeMap config,
  ) async {
    if (_closed) throw StateError('External plugin proxy is closed.');
    return transport.request('action.invoke', {
      'actionId': actionId,
      'config': config,
    }, timeout: requestTimeout);
  }

  Future<Object?> _handleHostRequest(String method, RuntimeMap params) async {
    if (!method.startsWith('storage.')) {
      throw UnsupportedError('Unsupported host RPC method: $method');
    }
    if (!externalManifest.permissions.contains('storage')) {
      throw StateError(
        'Plugin ${externalManifest.pluginId.value} lacks storage permission.',
      );
    }
    final storage = _scopedStorage;
    if (storage == null) {
      throw StateError('Host plugin storage is unavailable.');
    }
    final namespace = params['namespace']?.toString() ?? 'default';
    switch (method) {
      case 'storage.get':
        return storage.get('${params['key'] ?? ''}', namespace: namespace);
      case 'storage.set':
        await storage.set(
          '${params['key'] ?? ''}',
          params['value'],
          namespace: namespace,
        );
        return null;
      case 'storage.delete':
        return storage.delete('${params['key'] ?? ''}', namespace: namespace);
      case 'storage.listKeys':
        return storage.listKeys(namespace: namespace);
      case 'storage.increment':
        return storage.increment(
          '${params['key'] ?? ''}',
          (params['delta'] as num?) ?? 1,
          namespace: namespace,
        );
      default:
        throw UnsupportedError('Unsupported storage method: $method');
    }
  }
}
