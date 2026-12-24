import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/filesystem/bounded_reads.dart';

void main() {
  test('visits every item with a bounded number at a time', () async {
    var open = 0, most = 0;
    final seen = <int>{};
    await forEachBounded(List.generate(50, (i) => i), (item) async {
      open++;
      if (open > most) most = open;
      await Future<void>.delayed(const Duration(milliseconds: 1));
      seen.add(item);
      open--;
    }, concurrency: 4);
    expect(seen, hasLength(50));
    expect(most, 4);
  });
}
