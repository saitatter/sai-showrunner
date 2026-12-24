import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../schema/data_input.dart';
import '../../runtime/expression.dart';
import '../../services/plugin_event_hub.dart';
import '../../services/http_policy.dart';
import '../registry/plugin_contract.dart';
import 'contracts.dart';

typedef RemoteButtonNameLoader = Future<List<String>> Function();
typedef RemoteButtonStateReporter = void Function(String state);

final class RemoteButtonRuntime {
  RemoteButtonRuntime({
    required this.eventHub,
    this.host = '127.0.0.1',
    this.port = 8390,
    this.loadButtonNames,
    this.onStateChanged,
  });

  final DartPluginEventHub eventHub;
  final String host;
  final int port;
  final RemoteButtonNameLoader? loadButtonNames;
  final RemoteButtonStateReporter? onStateChanged;
  HttpServer? _server;
  Set<String> _trustedHosts = {};
  StreamSubscription<HttpRequest>? _subscription;

  int? get boundPort => _server?.port;

  Future<void> start() async {
    if (_server != null) return;
    _trustedHosts = await trustedHttpHosts(host);
    _server = await HttpServer.bind(host, port, shared: true);
    _subscription = _server!.listen(_handle);
    onStateChanged?.call('running');
  }

  Future<void> stop() async {
    final wasRunning = _server != null;
    await _subscription?.cancel();
    _subscription = null;
    await _server?.close(force: true);
    _server = null;
    if (wasRunning) onStateChanged?.call('stopped');
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      if (!isTrustedHttpRequest(request, hosts: _trustedHosts)) {
        await _json(request.response, HttpStatus.forbidden, null);
        return;
      }
      if (request.method == 'GET' && request.uri.path == '/buttons') {
        final buttons = await loadButtonNames?.call() ?? const <String>[];
        await _json(request.response, HttpStatus.ok, {'buttons': buttons});
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/buttons/press') {
        final name = request.uri.queryParameters['button']?.trim() ?? '';
        if (name.isEmpty) {
          await _json(request.response, HttpStatus.notFound, {});
          return;
        }
        eventHub.emit('remoteButton', {'name': name});
        await _json(request.response, HttpStatus.noContent, null);
        return;
      }
      await _json(request.response, HttpStatus.notFound, {});
    } on Object catch (error) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'error': error.toString()}));
      } on Object {
        // The response may already have started; closing it is still safe.
      }
      try {
        await request.response.close();
      } on Object {
        // Ignore a response that was already closed by the failed write.
      }
    }
  }

  Future<void> _json(HttpResponse response, int status, Object? body) async {
    response.statusCode = status;
    if (body != null) {
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode(body));
    }
    await response.close();
  }
}

const _buttonSchema = DartDataInputSchema(
  label: 'Remote button',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Button name',
      key: 'name',
      kind: DartDataInputKind.text,
      required: true,
    ),
  ],
);

DartPluginManifest createRemotePlugin({
  DartPluginEventHub? eventHub,
  RemoteButtonRuntime? runtime,
}) => DartPluginManifest(
  id: PluginId('remote'),
  name: 'Remote',
  settings: const [
    SettingSpec(
      id: SettingId('enabled'),
      displayName: 'Enable remote HTTP server',
      defaultValue: false,
    ),
    SettingSpec(
      id: SettingId('host'),
      displayName: 'Bind host',
      defaultValue: '127.0.0.1',
    ),
    SettingSpec(
      id: SettingId('port'),
      displayName: 'Bind port',
      defaultValue: 8390,
    ),
    SettingSpec(
      id: SettingId('apiBase'),
      displayName: 'Remote dashboard API base URL',
      defaultValue: 'https://api.ShowRunner.io',
    ),
  ],
  states: const [
    StateSpec(
      id: StateId('server'),
      displayName: 'Server',
      initialValue: 'stopped',
    ),
  ],
  triggers: eventHub == null
      ? const []
      : [
          TriggerSpec<RemoteButtonTriggerConfig, RuntimeMap>(
            pluginId: PluginId('remote'),
            triggerId: TriggerId('button'),
            displayName: 'Remote Button Pressed',
            configSchema: _buttonSchema,
            configCodec: remoteButtonTriggerConfigCodec,
            listen: () => eventHub.stream('remoteButton'),
            matches: (config, payload) =>
                config.name == payload['name']?.toString(),
          ),
        ],
);
