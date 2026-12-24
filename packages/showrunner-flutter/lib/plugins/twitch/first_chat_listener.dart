import 'dart:async';
import 'dart:io';

import '../../runtime/expression.dart';
import '../../services/bounded_event_stream.dart';
import '../runtime/provider_operation_policy.dart';

typedef TwitchChatConnector = Future<TwitchChatSocket> Function(Uri uri);

abstract interface class TwitchChatSocket {
  Stream<dynamic> get messages;
  void send(String line);
  Future<void> close();
}

Future<TwitchChatSocket> connectTwitchChat(Uri uri) async =>
    _WebSocketChat(await WebSocket.connect(uri.toString()));

final class _WebSocketChat implements TwitchChatSocket {
  const _WebSocketChat(this._socket);

  final WebSocket _socket;

  @override
  Stream<dynamic> get messages => _socket;

  @override
  void send(String line) => _socket.add('$line\r\n');

  @override
  Future<void> close() => _socket.close();
}

/// Reports viewers who write in the channel for the first time ever.
///
/// Twitch marks those messages only on its IRC chat (`first-msg=1`); EventSub
/// chat messages carry no such flag. Everything else comes from EventSub.
final class TwitchFirstChatListener {
  TwitchFirstChatListener({
    required this.accessToken,
    required this.loadLogin,
    required this.onFirstMessage,
    this.connect = connectTwitchChat,
    this.onStatusChanged,
    this.reconnectDelay = const Duration(seconds: 2),
    this.silenceTimeout = const Duration(minutes: 10),
  });

  final String accessToken;

  /// Login of the channel's own account, which is also its chat room.
  final Future<String> Function() loadLogin;

  /// Receives the message in the shape of an EventSub chat message.
  final void Function(RuntimeMap event) onFirstMessage;
  final TwitchChatConnector connect;
  final void Function()? onStatusChanged;
  final Duration reconnectDelay;

  /// Twitch pings about every five minutes; longer silence is a dead socket.
  final Duration silenceTimeout;

  Object? get lastError => _lastError;
  Object? _lastError;
  final _stop = Completer<void>();
  bool _started = false;
  bool get _stopped => _stop.isCompleted;
  TwitchChatSocket? _socket;

  // Chat may deliver a message more than once.
  final _seen = <String>{};

  /// Starting again, for example after a reconnect, has no effect.
  void start() {
    if (_started) return;
    _started = true;
    unawaited(_run());
  }

  /// Ends the listener for good. A connection still being opened is closed as
  /// soon as it answers, so an unreachable network does not delay this.
  Future<void> stop() async {
    if (_stopped) return;
    _stop.complete();
    await _socket?.close();
  }

  Future<void> _run() async {
    for (var attempt = 0; !_stopped; attempt++) {
      try {
        await _listen(onJoined: () => attempt = 0);
      } on TwitchChatSignInException catch (error) {
        _setError(error);
        return;
      } on EventBackpressureException catch (error) {
        _setError(error);
        return;
      } catch (error) {
        _setError(error);
      }
      if (_stopped) return;
      await Future.any([
        _stop.future,
        Future<void>.delayed(
          ProviderOperationPolicy.backoff(
            reconnectDelay,
            attempt,
            maximum: ProviderOperationPolicy.maxReconnectDelay,
          ),
        ),
      ]);
    }
  }

  Future<void> _listen({required void Function() onJoined}) async {
    final login = (await loadLogin()).toLowerCase();
    if (_stopped) return;
    final socket = await connect(Uri.parse('wss://irc-ws.chat.twitch.tv:443'));
    if (_stopped) return socket.close();
    _socket = socket;
    try {
      socket
        ..send('CAP REQ :twitch.tv/tags')
        ..send('PASS oauth:$accessToken')
        ..send('NICK $login')
        ..send('JOIN #$login');
      await for (final frame in socket.messages.timeout(silenceTimeout)) {
        if (_stopped) return;
        if (frame is! String) continue;
        for (final line in frame.split('\r\n')) {
          final message = TwitchChatLine.parse(line);
          switch (message?.command) {
            case 'PING':
              socket.send('PONG :${message!.text}');
            case '001':
              onJoined();
              _setError(null);
            case 'NOTICE' when _signInErrors.contains(message!.text):
              throw const TwitchChatSignInException();
            case 'PRIVMSG':
              final event = message!.firstMessage;
              final id = event?['message_id'];
              if (event == null || !_seen.add('$id')) continue;
              if (_seen.length > 1024) _seen.remove(_seen.first);
              onFirstMessage(event);
          }
        }
      }
    } finally {
      _socket = null;
      await socket.close();
    }
  }

  static const _signInErrors = {
    'Login authentication failed',
    'Login unsuccessful',
    'Improperly formatted auth',
  };

  void _setError(Object? error) {
    if (_stopped || error == _lastError) return;
    _lastError = error;
    onStatusChanged?.call();
  }
}

/// The saved sign-in predates the chat permission or is no longer valid.
final class TwitchChatSignInException implements Exception {
  const TwitchChatSignInException();

  @override
  String toString() => 'Twitch did not accept the sign-in for reading chat.';
}

/// One line of Twitch chat: `@tags :source COMMAND parameters :text`.
final class TwitchChatLine {
  const TwitchChatLine({
    required this.command,
    this.tags = const {},
    this.text = '',
  });

  static TwitchChatLine? parse(String line) {
    var rest = line;
    final tags = <String, String>{};
    if (rest.startsWith('@')) {
      final end = rest.indexOf(' ');
      if (end < 0) return null;
      for (final tag in rest.substring(1, end).split(';')) {
        final equals = tag.indexOf('=');
        if (equals > 0) {
          tags[tag.substring(0, equals)] = _unescape(tag.substring(equals + 1));
        }
      }
      rest = rest.substring(end + 1);
    }
    if (rest.startsWith(':')) {
      final end = rest.indexOf(' ');
      if (end < 0) return null;
      rest = rest.substring(end + 1);
    }
    final textStart = rest.indexOf(' :');
    final head = textStart < 0 ? rest : rest.substring(0, textStart);
    final command = head.split(' ').first;
    if (command.isEmpty) return null;
    return TwitchChatLine(
      command: command,
      tags: tags,
      text: textStart < 0 ? '' : rest.substring(textStart + 2),
    );
  }

  final String command;
  final Map<String, String> tags;
  final String text;

  /// This message as an EventSub chat message, when it is the viewer's first
  /// one here. Messages shared from another channel's chat do not count.
  RuntimeMap? get firstMessage {
    final source = tags['source-room-id'] ?? '';
    if (tags['first-msg'] != '1' ||
        (source.isNotEmpty && source != tags['room-id'])) {
      return null;
    }
    return {
      'broadcaster_user_id': tags['room-id'],
      'chatter_user_id': tags['user-id'],
      'chatter_user_name': tags['display-name'],
      'message_id': tags['id'],
      'message': {'text': text},
      'badges': [
        for (final badge in (tags['badges'] ?? '').split(','))
          if (badge.split('/') case [final set, final id])
            {'set_id': set, 'id': id},
      ],
    };
  }

  static String _unescape(String value) => value.replaceAllMapped(
    RegExp(r'\\(.?)'),
    (match) => switch (match[1]) {
      ':' => ';',
      's' => ' ',
      'r' => '\r',
      'n' => '\n',
      final other => other ?? '',
    },
  );
}
