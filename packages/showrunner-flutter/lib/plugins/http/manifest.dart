import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../services/provider_http_policy.dart';
import '../runtime/provider_operation_policy.dart';
import '../../schema/data_input.dart';
import '../../runtime/expression.dart';
import '../../services/plugin_event_hub.dart';
import '../../services/http_policy.dart';
import '../../services/structured_logger.dart';
import '../registry/plugin_contract.dart';
import 'contracts.dart';

const _endpointPrefix = '/plugins/endpoints';
const _endpointMethods = ['GET', 'POST', 'DELETE', 'PUT', 'PATCH'];

/// Hosts the dynamic HTTP routes used by HTTP endpoint triggers.
///
/// Routes are registered by the profile runtime when a profile containing the
/// trigger becomes active. Cancelling that trigger subscription removes the
/// route, which keeps the server aligned with the active profile set.
final class DartHttpEndpointService {
  DartHttpEndpointService({
    this.host = '127.0.0.1',
    this.port = 8181,
    this.maxBodyBytes = 1024 * 1024,
    this.requestTimeout = const Duration(seconds: 20),
  });

  final int maxBodyBytes;
  final Duration requestTimeout;

  final String host;
  final int port;
  HttpServer? _server;
  Future<void> _lifecycle = Future<void>.value();
  int _generation = 0;
  Set<String> _trustedHosts = {};
  final _routes = <_HttpEndpointRoute>[];
  final _requestHandlers = <DartHttpRequestHandler>[];
  final _webSocketHandlers = <DartHttpWebSocketHandler>[];

  int? get boundPort => _server?.port;

  void addRequestHandler(DartHttpRequestHandler handler) {
    _requestHandlers.add(handler);
  }

  void removeRequestHandler(DartHttpRequestHandler handler) {
    _requestHandlers.remove(handler);
  }

  void addWebSocketHandler(DartHttpWebSocketHandler handler) {
    _webSocketHandlers.add(handler);
  }

  void removeWebSocketHandler(DartHttpWebSocketHandler handler) {
    _webSocketHandlers.remove(handler);
  }

  Future<void> _serialize(Future<void> Function() operation) {
    final result = _lifecycle.then((_) => operation());
    _lifecycle = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<void> start() {
    final generation = _generation;
    return _serialize(() async {
      if (_server != null || generation != _generation) return;
      final hosts = await trustedHttpHosts(host);
      final server = await HttpServer.bind(host, port);
      if (generation != _generation) {
        await server.close(force: true);
        return;
      }
      _trustedHosts = hosts;
      _server = server;
      server.listen((request) => _handleRequest(request, generation));
    });
  }

  Stream<RuntimeMap> register(HttpEndpointConfig config) {
    final method = config.method.toUpperCase();
    final route = config.route?.trim() ?? '';
    if (!_endpointMethods.contains(method)) {
      throw ArgumentError.value(method, 'config.method');
    }
    if (route.isEmpty) {
      throw ArgumentError.value(route, 'config.route');
    }

    late final _HttpEndpointRoute endpoint;
    final controller = StreamController<RuntimeMap>.broadcast(
      sync: true,
      onCancel: () => _routes.remove(endpoint),
    );
    endpoint = _HttpEndpointRoute(
      method: method,
      route: _normalizeRoute(route),
      contextRoute: route,
      controller: controller,
    );
    _routes.add(endpoint);
    return controller.stream;
  }

  Future<void> stop() {
    _generation++;
    final routes = List<_HttpEndpointRoute>.of(_routes);
    _routes.clear();
    return _serialize(() async {
      final server = _server;
      _server = null;
      await server?.close(force: true);
      await Future.wait(routes.map((route) => route.controller.close()));
    });
  }

  Future<void> _handleRequest(HttpRequest request, int generation) async {
    var active = true;
    bool isActive() => active && generation == _generation;
    try {
      if (!isActive()) return;
      if (!isTrustedHttpRequest(request, hosts: _trustedHosts)) {
        await _respond(request, HttpStatus.forbidden);
        return;
      }
      await _dispatchRequest(request, isActive).timeout(requestTimeout);
    } on HttpBodyLimitException catch (error) {
      if (!error.responseSent) {
        await _respondQuietly(request, HttpStatus.requestEntityTooLarge);
      }
    } on TimeoutException {
      active = false;
      await _respondQuietly(request, HttpStatus.requestTimeout);
    } on ArgumentError {
      await _respondQuietly(request, HttpStatus.badRequest);
    } on FormatException {
      await _respondQuietly(request, HttpStatus.badRequest);
    } on Object catch (error, stackTrace) {
      StructuredLogger.instance.error(
        'http',
        'HTTP request failed',
        error: error,
        stackTrace: stackTrace,
      );
      await _respondQuietly(request, HttpStatus.internalServerError);
    } finally {
      active = false;
    }
  }

  Future<void> _respondQuietly(HttpRequest request, int status) async {
    try {
      await _respond(request, status);
    } on Object {
      request.response
          .detachSocket()
          .then((socket) => socket.destroy())
          .ignore();
    }
  }

  Future<void> _dispatchRequest(
    HttpRequest request,
    bool Function() isActive,
  ) async {
    if (WebSocketTransformer.isUpgradeRequest(request)) {
      final segments = request.uri.pathSegments;
      if (segments.length != 3 ||
          segments.first != 'overlays' ||
          segments.last != 'socket' ||
          _webSocketHandlers.isEmpty) {
        await _respond(request, HttpStatus.notFound);
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      try {
        for (final handler in List<DartHttpWebSocketHandler>.of(
          _webSocketHandlers,
        )) {
          if (!isActive()) break;
          if (!_webSocketHandlers.contains(handler)) continue;
          if (await handler(request, socket)) return;
        }
        await socket.close(WebSocketStatus.normalClosure);
      } on Object {
        await socket.close(WebSocketStatus.internalServerError);
        rethrow;
      }
      return;
    }
    for (final handler in List<DartHttpRequestHandler>.of(_requestHandlers)) {
      if (!isActive()) return;
      if (!_requestHandlers.contains(handler)) continue;
      if (await handler(request)) return;
    }
    if (!isActive()) return;
    final path = request.uri.path;
    if (!path.startsWith('$_endpointPrefix/')) {
      await _respond(request, HttpStatus.notFound);
      return;
    }
    final endpointPath = _normalizeRoute(
      path.substring(_endpointPrefix.length),
    );
    final method = request.method.toUpperCase();
    final matches =
        <({_HttpEndpointRoute route, Map<String, String> params})>[];
    for (final route in List<_HttpEndpointRoute>.of(_routes)) {
      if (route.method != method) continue;
      final params = _matchRoute(route.route, endpointPath);
      if (params != null) matches.add((route: route, params: params));
    }
    if (matches.isEmpty) {
      await _respond(request, HttpStatus.notFound);
      return;
    }

    final body = await _readRequestBody(request);
    if (!isActive()) return;
    final query = <String, dynamic>{
      for (final key in request.uri.queryParametersAll.keys)
        key: request.uri.queryParametersAll[key]!.length == 1
            ? request.uri.queryParametersAll[key]!.single
            : request.uri.queryParametersAll[key],
    };
    for (final match in matches) {
      if (!isActive()) return;
      if (!_routes.contains(match.route) || match.route.controller.isClosed) {
        continue;
      }
      match.route.controller.add({
        'method': method,
        'route': match.route.contextRoute,
        'params': match.params,
        'query': query,
        'body': body,
      });
    }
    await _respond(request, HttpStatus.created);
  }

  Future<dynamic> _readRequestBody(HttpRequest request) async {
    final raw = await readHttpText(
      request,
      maxBytes: maxBodyBytes,
      onLimit: () => _respond(request, HttpStatus.requestEntityTooLarge),
    ).timeout(requestTimeout);
    if (raw.isEmpty) return <String, dynamic>{};
    final mimeType = request.headers.contentType?.mimeType;
    if (mimeType == 'application/json' || mimeType == 'text/json') {
      try {
        return jsonDecode(raw);
      } on FormatException {
        return raw;
      }
    }
    if (mimeType == 'application/x-www-form-urlencoded') {
      return Uri.splitQueryString(raw);
    }
    return raw;
  }

  Future<void> _respond(HttpRequest request, int statusCode) async {
    request.response
      ..statusCode = statusCode
      ..headers.contentLength = 0;
    await request.response.close();
  }
}

typedef DartHttpRequestHandler = Future<bool> Function(HttpRequest request);
typedef DartHttpWebSocketHandler =
    Future<bool> Function(HttpRequest request, WebSocket socket);

final class _HttpEndpointRoute {
  const _HttpEndpointRoute({
    required this.method,
    required this.route,
    required this.contextRoute,
    required this.controller,
  });

  final String method;
  final String route;
  final String contextRoute;
  final StreamController<RuntimeMap> controller;
}

const _requestSchema = DartDataInputSchema(
  label: 'HTTP request',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'URL',
      key: 'url',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Method',
      key: 'method',
      kind: DartDataInputKind.enumeration,
      options: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'],
      required: true,
      defaultValue: 'GET',
    ),
    DartDataInputSchema(
      label: 'Query String',
      key: 'query',
      kind: DartDataInputKind.text,
    ),
    DartDataInputSchema(
      label: 'Content type',
      key: 'contentType',
      kind: DartDataInputKind.enumeration,
      options: [
        'application/json',
        'application/x-www-form-urlencoded',
        'text/plain',
      ],
      defaultValue: 'application/json',
    ),
    DartDataInputSchema(
      label: 'Headers (JSON)',
      key: 'headers',
      kind: DartDataInputKind.multilineText,
    ),
    DartDataInputSchema(
      label: 'Body',
      key: 'body',
      kind: DartDataInputKind.multilineText,
    ),
    DartDataInputSchema(
      label: 'Stop when the server reports an error',
      key: 'failOnHttpError',
      kind: DartDataInputKind.boolean,
      defaultValue: false,
    ),
  ],
);

const _requestResult = DartDataInputSchema(
  label: 'Returns',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Status code',
      key: 'status',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Succeeded',
      key: 'ok',
      kind: DartDataInputKind.boolean,
    ),
    DartDataInputSchema(
      label: 'Response text',
      key: 'body',
      kind: DartDataInputKind.text,
    ),
    DartDataInputSchema(
      label: 'Response data',
      key: 'data',
      kind: DartDataInputKind.text,
      graphEditor: DartGraphEditorHints(dataType: 'core.any'),
    ),
  ],
);

const _endpointSchema = DartDataInputSchema(
  label: 'HTTP Endpoint',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Method',
      key: 'method',
      kind: DartDataInputKind.enumeration,
      options: _endpointMethods,
      required: true,
      defaultValue: 'POST',
    ),
    DartDataInputSchema(
      label: 'Route',
      key: 'route',
      kind: DartDataInputKind.text,
      required: true,
    ),
  ],
);

DartPluginManifest createHttpPlugin({
  DartPluginEventHub? eventHub,
  DartHttpEndpointService? endpointService,
}) {
  final endpointStream = eventHub?.stream('httpEndpoint');
  return DartPluginManifest(
    id: PluginId('http'),
    name: 'HTTP',
    actions: [
      ActionSpec<HttpRequestConfig, RuntimeMap>(
        pluginId: PluginId('http'),
        actionId: ActionId('request'),
        displayName: 'Send HTTP Request',
        invoke: _httpRequest,
        configSchema: _requestSchema,
        resultSchema: _requestResult,
        configCodec: httpRequestConfigCodec,
      ),
    ],
    triggers: endpointStream == null && endpointService == null
        ? const []
        : [
            TriggerSpec<HttpEndpointConfig, RuntimeMap>(
              pluginId: PluginId('http'),
              triggerId: TriggerId('endpoint'),
              displayName: 'HTTP Request Received',
              listen: () => endpointStream ?? const Stream.empty(),
              listenForConfig: endpointService?.register,
              configSchema: _endpointSchema,
              configCodec: httpEndpointConfigCodec,
              matches: _matchesEndpoint,
            ),
          ],
  );
}

Future<RuntimeMap> _httpRequest(
  HttpRequestConfig config,
  EvaluationContext context,
) async {
  final urlStr = config.url ?? '';
  if (urlStr.isEmpty) {
    throw ArgumentError('HTTP request URL is required.');
  }
  final uri = Uri.parse(urlStr);
  final query = config.query;
  final requestUri = query == null || query.isEmpty
      ? uri
      : _appendQuery(uri, query);
  final method = (config.method ?? 'GET').toUpperCase();
  final token = context.cancellationToken;
  token?.throwIfCancelled();
  final scope = ProviderOperationScope();
  void abort() => unawaited(scope.close());
  token?.addListener(abort);
  try {
    return await runProviderHttp(
      scope: scope,
      policy: const ProviderOperationPolicy(),
      send: (client) => _exchange(client, method, requestUri, config),
    );
  } catch (_) {
    token?.throwIfCancelled();
    rethrow;
  } finally {
    token?.removeListener(abort);
  }
}

Future<RuntimeMap> _exchange(
  HttpClient client,
  String method,
  Uri requestUri,
  HttpRequestConfig config,
) async {
  final request = await client.openUrl(method, requestUri);
  final contentType = config.contentType;
  final body = config.body;
  if (body != null &&
      body.isNotEmpty &&
      contentType != null &&
      contentType.isNotEmpty) {
    final type = ContentType.parse(contentType);
    request.headers.contentType =
        type.charset == null && type.primaryType == 'text'
        ? ContentType(
            type.primaryType,
            type.subType,
            charset: 'utf-8',
            parameters: type.parameters,
          )
        : type;
  }
  final rawHeaders = config.headers;
  if (rawHeaders != null && rawHeaders.isNotEmpty) {
    try {
      final decoded = jsonDecode(rawHeaders);
      if (decoded is! Map) {
        throw FormatException('HTTP headers must be a JSON object.');
      }
      for (final entry in decoded.entries) {
        request.headers.add(entry.key.toString(), entry.value.toString());
      }
    } on FormatException {
      rethrow;
    }
  }
  if (body != null && body.isNotEmpty) {
    // Encoding the text here supports every language, and the explicit length
    // is what allows a body on GET requests.
    final charset = request.headers.contentType?.charset;
    final bytes = (Encoding.getByName(charset) ?? utf8).encode(body);
    request
      ..contentLength = bytes.length
      ..add(bytes);
  }
  final response = await request.close();
  final responseBody = await readProviderHttpText(
    response,
    const ProviderOperationPolicy(),
  );
  if (response.statusCode >= 400) {
    if (config.failOnHttpError) {
      throw HttpException('HTTP request failed (${response.statusCode}).');
    }
    StructuredLogger.instance.warning(
      'http',
      'HTTP request returned an error status.',
      details: {'statusCode': response.statusCode, 'host': requestUri.host},
    );
  }
  return {
    'status': response.statusCode,
    'ok': response.statusCode < 400,
    'body': responseBody,
    'data': _decodeResponse(response.headers.contentType, responseBody),
  };
}

Object? _decodeResponse(ContentType? type, String body) {
  if (type?.mimeType != 'application/json' && type?.mimeType != 'text/json') {
    return body;
  }
  try {
    return jsonDecode(body);
  } on FormatException {
    return body;
  }
}

Uri _appendQuery(Uri uri, String rawQuery) {
  final query = rawQuery.startsWith('?') ? rawQuery.substring(1) : rawQuery;
  if (query.isEmpty) return uri;
  final source = uri.toString();
  final fragmentIndex = source.indexOf('#');
  final base = fragmentIndex < 0 ? source : source.substring(0, fragmentIndex);
  final fragment = fragmentIndex < 0 ? '' : source.substring(fragmentIndex);
  final separator = base.contains('?')
      ? (base.endsWith('?') || base.endsWith('&') ? '' : '&')
      : '?';
  return Uri.parse('$base$separator$query$fragment');
}

bool _matchesEndpoint(HttpEndpointConfig config, RuntimeMap payload) {
  final configuredMethod = config.method.toUpperCase();
  final configuredRoute = _normalizeRoute(config.route ?? '');
  return configuredMethod == payload['method'] &&
      configuredRoute == _normalizeRoute(payload['route']?.toString() ?? '');
}

String _normalizeRoute(String route) {
  final trimmed = route.trim();
  if (trimmed.isEmpty) return '/';
  final withLeadingSlash = trimmed.startsWith('/') ? trimmed : '/$trimmed';
  if (withLeadingSlash.length == 1) return withLeadingSlash;
  return withLeadingSlash.replaceFirst(RegExp(r'/+$'), '');
}

Map<String, String>? _matchRoute(String route, String path) {
  final routeSegments = Uri.parse(route).pathSegments;
  final pathSegments = Uri.parse(path).pathSegments;
  if (routeSegments.length != pathSegments.length) return null;
  final params = <String, String>{};
  for (var index = 0; index < routeSegments.length; index++) {
    final expected = routeSegments[index];
    final actual = pathSegments[index];
    if (expected.startsWith(':') && expected.length > 1) {
      params[expected.substring(1)] = actual;
    } else if (expected != actual) {
      return null;
    }
  }
  return params;
}
