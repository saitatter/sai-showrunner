import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_event_workers.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_event.dart';
import 'package:showrunner_flutter/services/bounded_event_stream.dart';

void main() {
  test('first page history is not replayed as new events', () async {
    final hub = DartPluginEventHub();
    addTearDown(hub.dispose);
    final ids = <Object?>[];
    hub.stream('chatMessage').listen((event) => ids.add(event['messageId']));
    var page = 0;
    RuntimeMap message(String id, String at) => {
      'id': id,
      'snippet': {'type': 'textMessageEvent', 'publishedAt': at},
    };
    final worker = YouTubeLiveChatWorker(
      liveChatId: 'room',
      eventHub: hub,
      now: () => DateTime.utc(2026, 10, 20, 12),
      request: (_, _, _, _) async => {
        'nextPageToken': 'next',
        'items': page++ == 0
            ? [
                message('old', '2026-10-20T11:59:00Z'),
                message('new', '2026-10-20T12:00:01Z'),
              ]
            // Later pages are always new, even when clocks disagree.
            : [message('later', '2026-10-20T11:59:59Z')],
      },
    );
    await worker.pollOnce();
    await worker.pollOnce();
    await Future<void>.delayed(Duration.zero);
    expect(ids, ['new', 'later']);
  });

  test('moderation and gift events reach their own triggers', () async {
    final hub = DartPluginEventHub();
    addTearDown(hub.dispose);
    final events = <String, List<RuntimeMap>>{};
    for (final id in [
      'chatMessage',
      'membership',
      'youtubeMessageDeleted',
      'youtubeUserBanned',
    ]) {
      events[id] = [];
      hub.stream(id).listen(events[id]!.add);
    }
    final worker = YouTubeLiveChatWorker(
      liveChatId: 'room',
      eventHub: hub,
      request: (_, _, _, _) async => {
        'items': [
          {
            'id': 'm1',
            'snippet': {'type': 'textMessageEvent'},
          },
          {
            'id': 'm1',
            'snippet': {'type': 'tombstone', 'authorChannelId': 'author'},
          },
          for (final type in ['messageDeletedEvent', 'tombstone'])
            {
              'id': type == 'tombstone' ? 'm2' : 'd1',
              'snippet': {
                'type': type,
                if (type == 'messageDeletedEvent')
                  'messageDeletedDetails': {'deletedMessageId': 'm2'},
              },
              'authorDetails': {'channelId': 'mod', 'displayName': 'Mod'},
            },
          {
            'id': 'b1',
            'snippet': {
              'type': 'userBannedEvent',
              'userBannedDetails': {
                'bannedUserDetails': {
                  'channelId': 'spammer',
                  'displayName': 'Spammer',
                },
                'banType': 'temporary',
                'banDurationSeconds': '300',
              },
            },
            'authorDetails': {'channelId': 'mod', 'displayName': 'Mod'},
          },
          {
            'id': 'g1',
            'snippet': {
              'type': 'membershipGiftingEvent',
              'membershipGiftingDetails': {
                'giftMembershipsCount': 5,
                'giftMembershipsLevelName': 'Fans',
              },
            },
            'authorDetails': {'channelId': 'gifter', 'displayName': 'Gifter'},
          },
          {
            'id': 's1',
            'snippet': {
              'type': 'memberMilestoneChatEvent',
              'memberMilestoneChatDetails': {
                'memberLevelName': 'Fans',
                'memberMonth': 7,
                'userComment': 'hello',
              },
            },
          },
          {
            'id': 'p1',
            'snippet': {'type': 'pollEvent'},
          },
        ],
      },
    );
    await worker.pollOnce();
    await Future<void>.delayed(Duration.zero);
    expect(events['chatMessage'], hasLength(1));
    final [tombstone, moderated] = events['youtubeMessageDeleted']!;
    expect(tombstone['messageId'], 'm1');
    expect(tombstone['viewerId'], 'author');
    expect(moderated['messageId'], 'm2');
    expect(moderated['viewerId'], '');
    expect(moderated['viewerName'], '');
    final ban = events['youtubeUserBanned']!.single;
    expect(ban['viewerId'], 'spammer');
    expect(ban['banDurationSeconds'], 300);
    final [gift, milestone] = events['membership']!;
    expect(gift['giftCount'], 5);
    expect(gift['memberLevelName'], 'Fans');
    expect(milestone['memberMonth'], 7);
    expect(milestone['message'], 'hello');
  });

  test('polling honours the server interval and stops when offline', () async {
    final hub = DartPluginEventHub();
    addTearDown(hub.dispose);
    var requests = 0;
    final worker = YouTubeLiveChatWorker(
      liveChatId: 'room',
      eventHub: hub,
      interval: const Duration(milliseconds: 1),
      request: (_, _, _, _) async => ++requests < 2
          ? {'pollingIntervalMillis': 200, 'items': []}
          : {'offlineAt': '2026-10-20T12:00:00Z', 'items': []},
    );
    worker.start();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(requests, 1);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(requests, 2);
    expect(worker.state, ProviderWorkerState.stopped);
  });

  test(
    'overload preserves the page cursor and resumes without replaying accepted IDs',
    () async {
      final hub = DartPluginEventHub(pendingCapacity: 1);
      final values = <RuntimeMap>[], envelopes = <ProviderEventEnvelope>[];
      final subscription = hub.stream('chatMessage').listen(values.add)
        ..pause();
      hub.providerEvents.listen(envelopes.add);
      var requests = 0;
      final worker = YouTubeLiveChatWorker(
        liveChatId: 'room',
        eventHub: hub,
        now: () => DateTime.utc(2026, 10, 20, 11),
        interval: const Duration(hours: 1),
        request: (_, _, query, _) async {
          requests++;
          expect(query['pageToken'], requests < 3 ? isNull : 'next');
          return {
            'nextPageToken': 'next',
            'items': requests < 3
                ? [
                    for (final id in ['first', 'retry'])
                      {
                        'id': id,
                        'snippet': {
                          'type': 'textMessageEvent',
                          'publishedAt': '2026-10-20T12:00:00Z',
                        },
                      },
                  ]
                : [],
          };
        },
      );
      await worker.pollOnce();
      expect(worker.state, ProviderWorkerState.error);
      expect(worker.lastError, isA<EventBackpressureException>());
      subscription.resume();
      await Future<void>.delayed(Duration.zero);
      worker.start();
      await worker.pollOnce();
      await Future<void>.delayed(Duration.zero);
      expect(values.map((event) => event['messageId']), ['first', 'retry']);
      expect(envelopes.map((event) => event.providerEventId), [
        'first',
        'retry',
      ]);
      expect(envelopes.first.platform, ProviderPlatform.youtube);
      expect(envelopes.first.channelId, 'room');
      expect(envelopes.first.occurredAt, DateTime.utc(2026, 10, 20, 12));
      await worker.pollOnce();
      await worker.stop();
      await subscription.cancel();
      await hub.dispose();
    },
  );

  test(
    'a previous generation cannot clear a restarted poll or report it healthy',
    () async {
      final hub = DartPluginEventHub();
      final oldResponse = Completer<RuntimeMap>(),
          newResponse = Completer<RuntimeMap>();
      var requests = 0;
      final worker = YouTubeLiveChatWorker(
        liveChatId: 'isolated',
        eventHub: hub,
        interval: const Duration(hours: 1),
        request: (_, _, _, _) =>
            ++requests == 1 ? oldResponse.future : newResponse.future,
      );
      final oldPoll = worker.pollOnce();
      await worker.stop();
      worker.start();
      final currentPoll = worker.pollOnce();
      expect(worker.state, ProviderWorkerState.starting);
      oldResponse.complete({'items': []});
      await oldPoll;
      expect(identical(worker.pollOnce(), currentPoll), isTrue);
      expect(worker.state, ProviderWorkerState.starting);
      newResponse.complete({'items': []});
      await currentPoll;
      expect(worker.state, ProviderWorkerState.running);
      expect(requests, 2);
      await worker.stop();
      await hub.dispose();
    },
  );

  test(
    'concurrent polls share one request and late success is ignored after stop',
    () async {
      final hub = DartPluginEventHub();
      final response = Completer<RuntimeMap>();
      var requests = 0;
      final messages = <RuntimeMap>[];
      final subscription = hub.stream('chatMessage').listen(messages.add);
      final worker = YouTubeLiveChatWorker(
        liveChatId: 'isolated',
        eventHub: hub,
        request: (_, _, _, _) {
          requests++;
          return response.future;
        },
      );
      final first = worker.pollOnce(), second = worker.pollOnce();
      expect(identical(first, second), isTrue);
      expect(requests, 1);
      await worker.stop();
      response.complete({
        'items': [
          {
            'snippet': {'type': 'textMessageEvent'},
          },
        ],
      });
      await Future.wait([first, second]);
      await Future<void>.delayed(Duration.zero);
      expect(messages, isEmpty);
      expect(worker.state, ProviderWorkerState.stopped);
      expect(worker.lastSuccessAt, isNull);
      await worker.pollOnce();
      expect(requests, 1);
      await subscription.cancel();
      await hub.dispose();
    },
  );

  test('late request failure cannot revive diagnostics after stop', () async {
    final hub = DartPluginEventHub();
    final response = Completer<RuntimeMap>();
    var errors = 0;
    final worker = YouTubeLiveChatWorker(
      liveChatId: 'isolated',
      eventHub: hub,
      onError: (_) => errors++,
      request: (_, _, _, _) => response.future,
    );
    final polling = worker.pollOnce();
    await worker.stop();
    response.completeError(StateError('Request completed after shutdown'));
    await polling;
    expect(worker.state, ProviderWorkerState.stopped);
    expect(worker.failureCount, 0);
    expect(errors, 0);
    await hub.dispose();
  });

  test(
    'polls YouTube live chat and emits typed events with the next page token',
    () async {
      final hub = DartPluginEventHub();
      final messages = <RuntimeMap>[];
      final memberships = <RuntimeMap>[];
      final stickers = <RuntimeMap>[];
      final messageSubscription = hub
          .stream('chatMessage')
          .listen(messages.add);
      final membershipSubscription = hub
          .stream('membership')
          .listen(memberships.add);
      final stickerSubscription = hub
          .stream('superSticker')
          .listen(stickers.add);
      var requestCount = 0;
      final worker = YouTubeLiveChatWorker(
        liveChatId: 'chat-1',
        eventHub: hub,
        request: (method, path, query, body) async {
          requestCount++;
          expect(query['liveChatId'], 'chat-1');
          if (requestCount == 2) expect(query['pageToken'], 'page-2');
          return {
            'nextPageToken': 'page-2',
            'items': [
              {
                'snippet': {
                  'type': requestCount == 1
                      ? 'textMessageEvent'
                      : 'superStickerEvent',
                },
              },
            ],
          };
        },
      );

      await worker.pollOnce();
      await worker.pollOnce();
      await Future<void>.delayed(Duration.zero);

      expect(messages, hasLength(1));
      expect(memberships, isEmpty);
      expect(stickers, hasLength(1));
      await messageSubscription.cancel();
      await membershipSubscription.cancel();
      await stickerSubscription.cancel();
      await hub.dispose();
    },
  );

  test('reports polling failures through worker diagnostics', () async {
    final hub = DartPluginEventHub();
    var statusChanges = 0;
    final worker = YouTubeLiveChatWorker(
      liveChatId: 'chat-1',
      eventHub: hub,
      onStatusChanged: () => statusChanges++,
      request: (method, path, query, body) async {
        throw StateError('YouTube is offline');
      },
    );

    await worker.pollOnce();

    expect(worker.state, ProviderWorkerState.error);
    expect(worker.failureCount, 1);
    expect(worker.lastError, isA<StateError>());
    expect(statusChanges, greaterThan(0));
    await worker.stop();
    expect(worker.state, ProviderWorkerState.stopped);
    await hub.dispose();
  });
}
