import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_contract.dart';
import 'package:showrunner_flutter/plugins/twitch/actions.dart';
import 'package:showrunner_flutter/plugins/twitch/event_worker.dart';
import 'package:showrunner_flutter/plugins/twitch/first_chat_listener.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  late DartPluginEventHub hub;
  late _Socket socket;
  late TwitchEventSubWorker worker;
  late List<DartTriggerContract> triggers;

  setUp(() {
    hub = DartPluginEventHub();
    socket = _Socket();
    worker = TwitchEventSubWorker(
      accessToken: 'token',
      clientId: 'client',
      broadcasterId: 'me',
      eventHub: hub,
      subscriptions: const [],
      request: (_, _, _, _) async => {},
      socketFactory: (_) async {
        scheduleMicrotask(
          () => socket.add({
            'payload': {
              'session': {'id': 'session'},
            },
          }),
        );
        return socket;
      },
    );
    triggers = createTwitchPlugin(
      TwitchTransport((_, _, _, _) async => {}),
      eventHub: hub,
    ).triggers;
  });
  tearDown(() async {
    await worker.stop();
    await hub.dispose();
  });

  DartTriggerContract trigger(String id) =>
      triggers.singleWhere((item) => item.triggerId.value == id);

  /// What an automation starting with [id] and [config] would receive.
  List<RuntimeMap> received(String id, [RuntimeMap config = const {}]) {
    final contract = trigger(id);
    final events = <RuntimeMap>[];
    final subscription =
        (contract.listenForRuntime(config) ?? contract.listenFromRuntime())
            .where((event) => contract.matchesRuntime(config, event))
            .listen(events.add);
    addTearDown(subscription.cancel);
    return events;
  }

  var sequence = 0;
  void notify(String type, RuntimeMap event) => socket.add({
    'metadata': {
      'message_type': 'notification',
      'message_id': 'notice-${sequence++}',
    },
    'payload': {
      'subscription': {'type': type},
      'event': event,
    },
  });

  RuntimeMap chat(String id, String name, {String? source}) => {
    'broadcaster_user_id': 'me',
    'chatter_user_id': id,
    'chatter_user_name': name,
    'message_id': 'message-${sequence++}',
    'message': {'text': 'hi', 'fragments': <Object>[]},
    'source_broadcaster_user_id': source,
  };

  RuntimeMap moderate(String action, [RuntimeMap? details]) => {
    'broadcaster_user_id': 'me',
    'moderator_user_id': 'me',
    'action': action,
    'raid': null,
    'unraid': null,
    action: details,
  };

  test('raids report their target when started and canceled', () async {
    await worker.start();
    final started = received('raidStarted');
    final canceled = received('raidCanceled');
    final timeouts = received('timeout');
    notify(
      'channel.moderate',
      moderate('raid', {
        'user_id': '7',
        'user_login': 'friend',
        'user_name': 'Friend',
        'viewer_count': 42,
      }),
    );
    notify(
      'channel.moderate',
      moderate('unraid', {'user_id': '7', 'user_name': 'Friend'}),
    );
    // Timeouts already arrive as channel.ban and must not start twice.
    notify('channel.moderate', moderate('timeout', {'user_id': '9'}));
    await pumpEventQueue();
    expect(started, [
      {'targetBroadcasterId': '7', 'targetName': 'Friend', 'viewers': 42},
    ]);
    expect(canceled, [
      {'targetBroadcasterId': '7', 'targetName': 'Friend'},
    ]);
    expect(timeouts, isEmpty);
  });

  test('raids and shoutouts name the other channel', () async {
    await worker.start();
    final raid = received('raid');
    final raidOut = received('raidOut');
    final sent = received('shoutoutSent');
    final from = {
      'from_broadcaster_user_id': '7',
      'from_broadcaster_user_name': 'Friend',
    };
    final to = {
      'to_broadcaster_user_id': '7',
      'to_broadcaster_user_name': 'Friend',
    };
    const me = 'broadcaster_user_id';
    notify('channel.raid', {...from, 'to_$me': 'me', 'viewers': 3});
    notify('channel.raid', {...to, 'from_$me': 'me', 'viewers': 4});
    notify('channel.shoutout.create', {...to, me: 'me'});
    await pumpEventQueue();
    final friend = {'viewerId': '7', 'viewerName': 'Friend'};
    expect(raid, [
      {...friend, 'targetBroadcasterId': 'me', 'viewers': 3},
    ]);
    expect(raidOut, [
      {...friend, 'targetBroadcasterId': '7', 'viewers': 4},
    ]);
    expect(sent, [friend]);
  });

  testWidgets('the raid warning counts back from 90 seconds', (time) async {
    const raid = {'targetBroadcasterId': '7', 'targetName': 'Friend'};
    final early = received('beforeRaid', {'advance': 30});
    final standard = received('beforeRaid');
    await time.pump();

    hub.emit('raidStarted', raid);
    await time.pump();
    await time.pump(const Duration(seconds: 59));
    expect(early, isEmpty);
    await time.pump(const Duration(seconds: 1));
    expect(early, [raid]);
    expect(standard, isEmpty);
    await time.pump(const Duration(seconds: 20));
    expect(standard, [raid]);

    for (final end in ['raidCanceled', 'raidOut']) {
      hub.emit('raidStarted', raid);
      await time.pump();
      await time.pump(const Duration(seconds: 10));
      hub.emit(end, raid);
      await time.pump();
      await time.pump(const Duration(minutes: 5));
    }
    expect(early, hasLength(1));
    expect(standard, hasLength(1));
  });

  test('viewers walk on once per stream', () async {
    await worker.start();
    final everyone = received('walkon');
    final chosen = received('walkon', {
      'viewers': ['@ana', ''],
    });
    notify('channel.chat.message', chat('1', 'Ana'));
    notify('channel.chat.message', chat('1', 'Ana'));
    notify('channel.chat.message', chat('2', 'Bob'));
    // Shared chat repeats messages written in another channel.
    notify('channel.chat.message', chat('3', 'Elsewhere', source: 'other'));
    await pumpEventQueue();
    expect(everyone, [
      {'viewerId': '1', 'viewerName': 'Ana'},
      {'viewerId': '2', 'viewerName': 'Bob'},
    ]);
    expect(chosen, hasLength(1));

    notify('stream.online', {'broadcaster_user_id': 'me', 'type': 'live'});
    notify('channel.chat.message', chat('1', 'Ana'));
    await pumpEventQueue();
    expect(everyone, hasLength(3));
    expect(chosen, hasLength(2));
  });

  test('watch streaks carry their length and can require a minimum', () async {
    await worker.start();
    final all = received('watchstreak');
    final long = received('watchstreak', {'minimum': 10});
    final messages = received('chat');
    for (final count in [3, 10]) {
      notify('channel.chat.notification', {
        ...chat('1', 'Ana'),
        'notice_type': 'watch_streak',
        'watch_streak': {'streak_count': count, 'channel_points_awarded': 350},
      });
    }
    await pumpEventQueue();
    expect(all.first, {
      'viewerId': '1',
      'viewerName': 'Ana',
      'streak': 3,
      'channelPoints': 350,
      'message': 'hi',
    });
    expect(all, hasLength(2));
    expect(long.map((event) => event['streak']), [10]);
    expect(messages, isEmpty);
  });

  group('first-time chat', () {
    String line(String id, {String first = '1', String extra = ''}) =>
        '@badges=vip/1,subscriber/12;display-name=New\\sViewer;first-msg=$first;'
        'id=$id;room-id=12826;${extra}user-id=141981764;user-type= '
        ':new!new@new.tmi.twitch.tv PRIVMSG #me :hello: world\r\n';

    TwitchFirstChatListener listen(_ChatSocket Function() connect) {
      final listener = TwitchFirstChatListener(
        accessToken: 'token',
        loadLogin: () async => 'Me',
        onFirstMessage: worker.emitFirstTimeChat,
        connect: (_) async => connect(),
        reconnectDelay: Duration.zero,
      )..start();
      addTearDown(listener.stop);
      return listener;
    }

    test('reports a marked message once and answers pings', () async {
      final events = received('firstTimeChat');
      final chat = _ChatSocket();
      final listener = listen(() => chat);
      await pumpEventQueue();
      expect(chat.sent, [
        'CAP REQ :twitch.tv/tags',
        'PASS oauth:token',
        'NICK me',
        'JOIN #me',
      ]);
      chat.messages$.add(
        ':tmi.twitch.tv 001 me :Welcome, GLHF!\r\nPING :tmi.twitch.tv\r\n',
      );
      chat.messages$.add(line('a') + line('a') + line('b', first: '0'));
      chat.messages$.add(line('c', extra: 'source-room-id=999;'));
      await pumpEventQueue();
      expect(chat.sent.last, 'PONG :tmi.twitch.tv');
      expect(events, [
        {
          'viewerId': '141981764',
          'viewerName': 'New Viewer',
          'platform': 'twitch',
          'message': 'hello: world',
          'messageId': 'a',
          'badges': 'vip,subscriber',
        },
      ]);
      await listener.stop();
      expect(chat.closed, isTrue);
    });

    test('reconnects, but not with a rejected sign-in', () async {
      final sockets = <_ChatSocket>[];
      final listener = listen(() {
        sockets.add(_ChatSocket());
        return sockets.last;
      });
      await pumpEventQueue();
      await sockets.single.close();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(sockets, hasLength(2));
      sockets.last.messages$.add(
        ':tmi.twitch.tv NOTICE * :Login authentication failed\r\n',
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(sockets, hasLength(2));
      expect(sockets.last.closed, isTrue);
      expect(listener.lastError, isA<TwitchChatSignInException>());
      expect('${listener.lastError}', isNot(contains('token')));
    });
  });

  test('every trigger that needs its own subscription has one', () {
    final types = {
      for (final item in defaultTwitchEventSubSubscriptions('me'))
        item.type: item,
    };
    expect(types, contains('stream.online'));
    expect(types['channel.moderate']!.version, '2');
    expect(types['channel.moderate']!.condition, {
      'broadcaster_user_id': 'me',
      'moderator_user_id': 'me',
    });
  });
}

final class _Socket implements EventSubSocket {
  final _messages = StreamController<dynamic>();

  void add(RuntimeMap message) => _messages.add(jsonEncode(message));

  @override
  Stream<dynamic> get messages => _messages.stream;

  @override
  Future<void> close([int? code, String? reason]) async {
    unawaited(_messages.close());
  }
}

final class _ChatSocket implements TwitchChatSocket {
  final messages$ = StreamController<dynamic>();
  final sent = <String>[];
  bool get closed => messages$.isClosed;

  @override
  Stream<dynamic> get messages => messages$.stream;

  @override
  void send(String line) => sent.add(line);

  @override
  Future<void> close() async => unawaited(messages$.close());
}
