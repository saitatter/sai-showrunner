import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../persistence/filesystem/safe_path.dart';
import 'package:showrunner_flutter/runtime/chat/unified_chat_runtime.dart';
import 'dock_protocol.dart';

/// Owns routing for one immutable loopback dock listener, never app settings.
final class ChatDockHttpHandler {
  ChatDockHttpHandler({
    required this.runtime,
    required this.root,
    required this.port,
    required this.token,
  }) {
    runtime.addListener(_chatChanged);
    runtime.commands.addListener(_chatChanged);
  }
  final UnifiedChatRuntime runtime;
  final Directory root;
  final int port;
  final String token;
  bool _closed = false;

  /// Tells answers of this listener apart from those before a restart.
  final String _session = DateTime.now().microsecondsSinceEpoch.toRadixString(
    36,
  );
  int _revision = 0;
  void _chatChanged() => _revision++;

  void close() {
    if (_closed) return;
    _closed = true;
    runtime.removeListener(_chatChanged);
    runtime.commands.removeListener(_chatChanged);
  }

  (Object, Object, Object, bool)? _catalogSource;
  int _catalogRevision = 0;

  /// Changes with anything that feeds the composer suggestions.
  String get _catalog {
    final source = (
      runtime.emotes,
      runtime.commands.commands,
      runtime.configuredActions,
      runtime.preferences.animatedEmotes,
    );
    if (source != _catalogSource) {
      _catalogSource = source;
      _catalogRevision++;
    }
    return '$_session-$_catalogRevision';
  }

  /// The dock asks once a second. An unchanged chat gets an empty answer and a
  /// dock that knows the catalog of emotes and commands gets only the chat.
  Future<void> _respondWithChat(HttpRequest request) async {
    final tag = '"$_session-$_revision"';
    request.response.headers.set(HttpHeaders.etagHeader, tag);
    if (request.headers.value(HttpHeaders.ifNoneMatchHeader) == tag) {
      return _respond(request, HttpStatus.notModified);
    }
    final catalog = _catalog;
    return _respond(request, HttpStatus.ok, {
      ...chatDockSnapshot(
        runtime,
        includeCatalog:
            request.headers.value('x-showrunner-catalog') != catalog,
      ),
      'catalog': catalog,
    });
  }

  Future<void> handle(HttpRequest request) async {
    try {
      if (_closed) {
        return await _respond(request, HttpStatus.serviceUnavailable);
      }
      request.response.headers.set('Cache-Control', 'no-store');
      request.response.headers.set('Referrer-Policy', 'no-referrer');
      request.response.headers.set('X-Content-Type-Options', 'nosniff');
      request.response.headers.set(
        'Content-Security-Policy',
        "default-src 'self'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' https://static-cdn.jtvnw.net https://yt3.ggpht.com https://yt4.ggpht.com https://yt3.googleusercontent.com https://kick.com https://files.kick.com https://cdn.betterttv.net https://cdn.frankerfacez.com https://cdn.7tv.app https://cdn.7tv.io; object-src 'none'; base-uri 'none'",
      );
      final origin = 'http://127.0.0.1:$port';
      if (request.headers.value('host') != '127.0.0.1:$port' ||
          (request.headers.value('origin') != null &&
              request.headers.value('origin') != origin)) {
        return await _respond(request, HttpStatus.forbidden);
      }
      final path = request.uri.path;
      if (path.startsWith('/api/')) {
        if (request.headers.value('x-showrunner-chat') != token) {
          return await _respond(request, HttpStatus.unauthorized);
        }
        if (path == '/api/chat' && request.method == 'GET') {
          return await _respondWithChat(request);
        }
        if (request.method != 'POST') {
          return await _respond(request, HttpStatus.methodNotAllowed);
        }
        final bytes = <int>[];
        await for (final chunk in request.timeout(
          const Duration(seconds: 10),
        )) {
          bytes.addAll(chunk);
          if (bytes.length > (path == '/api/preferences' ? 262144 : 8192)) {
            return await _respond(request, HttpStatus.requestEntityTooLarge);
          }
        }
        if (_closed) {
          return await _respond(request, HttpStatus.serviceUnavailable);
        }
        Object? payload;
        try {
          payload = jsonDecode(utf8.decode(bytes));
        } on FormatException {
          throw const ChatDockProtocolException('invalid_json');
        }
        final command = ChatDockRequest.parse(path, payload);
        if (command is ChatDockProfile) {
          return await _respond(
            request,
            HttpStatus.ok,
            await command.execute(runtime),
          );
        }
        if (command is ChatDockSendMany) {
          final result = await command.execute(runtime);
          return await _respond(request, HttpStatus.ok, {
            'ok': result.succeeded,
            'delivered': {
              for (final entry in result.delivered.entries)
                entry.key.name: entry.value,
            },
          });
        }
        await command.execute(runtime);
        return await _respond(request, HttpStatus.ok, {'ok': true});
      }
      if (request.method != 'GET') {
        return await _respond(request, HttpStatus.methodNotAllowed);
      }
      File file;
      if (path == '/chat-dock') {
        file = await containedFile(root, ['chat-dock.html']);
      } else if (request.uri.pathSegments case [
        'overlays',
        'assets',
        final String name,
      ]) {
        file = await containedFile(root, ['assets', name]);
      } else {
        return await _respond(request, HttpStatus.notFound);
      }
      if (!await file.exists()) {
        return await _respond(request, HttpStatus.notFound);
      }
      request.response.headers.contentType = switch (file.path
          .split('.')
          .last) {
        'html' => ContentType.html,
        'css' => ContentType('text', 'css'),
        'js' => ContentType('application', 'javascript'),
        _ => ContentType.binary,
      };
      await request.response.addStream(file.openRead());
      await request.response.close();
    } on ChatDockProtocolException catch (error) {
      await _safeError(request, error.status, error.code);
    } on FormatException {
      await _safeError(request, HttpStatus.badRequest, 'invalid_request');
    } on TimeoutException {
      await _safeError(request, HttpStatus.requestTimeout, 'request_timeout');
    } on Object {
      await _safeError(request, HttpStatus.badGateway, 'operation_failed');
    }
  }

  Future<void> _safeError(HttpRequest request, int status, String code) async {
    try {
      await _respond(request, status, {'error': code});
    } on Object {
      /* A disconnected browser owns its abandoned response. */
    }
  }

  Future<void> _respond(HttpRequest request, int code, [Object? body]) async {
    request.response.statusCode = code;
    if (body != null) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(body));
    }
    await request.response.close();
  }
}
