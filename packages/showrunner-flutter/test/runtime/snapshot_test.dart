import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/runtime/snapshot.dart';

void main() {
  test('snapshots are detached once and shared afterwards', () {
    final source = <String, Object?>{
      'list': [
        1,
        {'a': 2},
      ],
    };
    final frozen = freezeRuntimeMap(source);
    (source['list'] as List).add(3);
    expect(frozen, {
      'list': [
        1,
        {'a': 2},
      ],
    });
    expect(() => (frozen['list'] as List).add(3), throwsUnsupportedError);
    expect(freezeRuntimeMap(frozen), same(frozen));
    expect(freezeRuntimeMap({'inner': frozen})['inner'], same(frozen));

    final copy = copyRuntimeMap(frozen);
    (copy['list'] as List).add(3);
    expect(frozen['list'], hasLength(2));
  });
}
