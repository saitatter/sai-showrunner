import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:showrunner_flutter/persistence/sqlite_command_counter_store.dart';

void main() {
  late Directory root;
  late SqliteCommandCounterStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('counter-store-');
    store = SqliteCommandCounterStore(root);
  });
  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  test(
    'imports once, preserves JSON and keeps acceptance separate from outcome',
    () async {
      final file = File('${root.path}/state/chat-command-counters.json');
      await file.parent.create();
      final text = jsonEncode({
        'version': 1,
        'counters': {
          'hello': {
            'accepted': 5,
            'dispatched': 4,
            'failed': 1,
            'users': {'twitch:one': 5},
          },
        },
      });
      await file.writeAsString(text);
      expect((await store.load())['hello']!.accepted, 5);
      final accepted = await store.increment(
        'hello',
        accepted: 1,
        userIdentity: 'youtube:one',
        persistCounter: true,
        persistUserCounter: true,
      );
      expect(accepted.accepted, 6);
      expect(accepted.dispatched, 4);
      expect(accepted.users, {'youtube:one': 1});
      await store.close();
      store = SqliteCommandCounterStore(root);
      expect((await store.load())['hello']!.accepted, 6);
      await store.increment(
        'hello',
        dispatched: 1,
        persistCounter: true,
        persistUserCounter: true,
      );
      final loaded = (await store.load())['hello']!;
      expect(loaded.dispatched, 5);
      expect(loaded.users, {'twitch:one': 5, 'youtube:one': 1});
      expect(await file.readAsString(), text);
    },
  );

  test(
    'concurrent owners increment atomically and close independently',
    () async {
      final other = SqliteCommandCounterStore(root);
      try {
        await Future.wait(
          List.generate(
            50,
            (index) => (index.isEven ? store : other).increment(
              'shared',
              accepted: 1,
              userIdentity: 'kick:one',
              persistCounter: true,
              persistUserCounter: true,
            ),
          ),
        );
        await other.close();
        final loaded = (await store.load())['shared']!;
        expect(loaded.accepted, 50);
        expect(loaded.users['kick:one'], 50);
      } finally {
        await other.close();
      }
    },
  );

  test('targeted reset preserves other commands and user identities', () async {
    for (final id in ['a', 'b']) {
      for (final user in ['twitch:one', 'youtube:one']) {
        await store.increment(
          id,
          accepted: 1,
          userIdentity: user,
          persistCounter: true,
          persistUserCounter: true,
        );
      }
    }
    await store.reset('a', usersOnly: true, userIdentity: 'twitch:one');
    var loaded = await store.load();
    expect(loaded['a']!.accepted, 2);
    expect(loaded['a']!.users, {'youtube:one': 1});
    expect(loaded['b']!.users, hasLength(2));
    await store.reset('a');
    loaded = await store.load();
    expect(loaded['a']!.accepted, 0);
    expect(loaded['a']!.users, isEmpty);
    expect(loaded['b']!.accepted, 2);
  });

  test('invalid legacy state remains intact and blocks writes', () async {
    final file = File('${root.path}/state/chat-command-counters.json');
    await file.parent.create();
    await file.writeAsString('{"version":99,"counters":{}}');
    await expectLater(store.load(), throwsFormatException);
    await expectLater(
      store.increment(
        'a',
        accepted: 1,
        persistCounter: true,
        persistUserCounter: true,
      ),
      throwsFormatException,
    );
    expect(await file.readAsString(), '{"version":99,"counters":{}}');
  });

  test(
    'rejects a foreign database without changing its schema or journal',
    () async {
      await Directory('${root.path}/state').create();
      final db = sqlite3.open(
        '${root.path}/state/chat-command-counters.sqlite',
      );
      db.execute('CREATE TABLE foreign_data (secret TEXT)');
      db.execute("INSERT INTO foreign_data VALUES ('preserve')");
      db.close();
      await expectLater(store.load(), throwsFormatException);
      final check = sqlite3.open(
        '${root.path}/state/chat-command-counters.sqlite',
      );
      try {
        expect(
          check.select('PRAGMA journal_mode').single.values.single,
          'delete',
        );
        expect(
          check.select('SELECT secret FROM foreign_data').single['secret'],
          'preserve',
        );
      } finally {
        check.close();
      }
    },
  );

  test(
    'missing owned database is never recreated from the retained JSON',
    () async {
      await store.load();
      await store.close();
      await File('${root.path}/state/chat-command-counters.sqlite').delete();
      store = SqliteCommandCounterStore(root);
      await expectLater(store.load(), throwsFormatException);
      expect(
        await File('${root.path}/state/chat-command-counters.sqlite').exists(),
        isFalse,
      );
    },
  );
}
