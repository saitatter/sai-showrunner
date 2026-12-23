import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/features/dashboard/layout.dart';

void main() {
  const a = DashboardWidgetOption(id: 'a');
  const b = DashboardWidgetOption(
    id: 'b',
    defaultWidth: DashboardWidgetWidth.half,
  );
  const optional = DashboardWidgetOption(id: 'c', shownByDefault: false);
  List<String> ids(DashboardLayout layout) => [
    for (final item in layout.placements) item.id,
  ];

  test('new widgets appear unless they are optional or were removed', () {
    final layout = DashboardLayout(
      removed: ['a'],
    ).withAvailable([a, b, optional]);
    expect(ids(layout), ['b']);
    expect(layout.placements.single.width, DashboardWidgetWidth.half);
    expect(ids(layout.add(optional).add(a)), ['b', 'c', 'a']);
    expect(layout.add(a).removed, isEmpty);
  });

  test('moves in both directions and ignores unknown widgets', () {
    final layout = DashboardLayout().withAvailable([a, b]).add(optional);
    expect(ids(layout.moveTo('a', 'c')), ['b', 'c', 'a']);
    expect(ids(layout.moveTo('c', 'a')), ['c', 'a', 'b']);
    expect(layout.moveTo('missing', 'a'), same(layout));
  });

  test('round trips and retains widgets that are not available now', () {
    final layout = DashboardLayout(
      placements: const [
        DashboardPlacement('queue:gone', DashboardWidgetWidth.half),
      ],
    ).withAvailable([a, b]).remove('b').toggleWidth('a');
    final restored = DashboardLayout.fromStored(layout.toStored())!;
    expect(restored.placements, layout.placements);
    expect(ids(restored), ['queue:gone', 'a']);
    expect(restored.removed, {'b'});
  });

  test('malformed stored layouts select defaults or drop bad entries', () {
    expect(DashboardLayout.fromStored(null), isNull);
    expect(DashboardLayout.fromStored({'widgets': 'x'}), isNull);
    final layout = DashboardLayout.fromStored({
      'widgets': [
        {'id': 'a', 'width': 'half'},
        {'id': 'a'},
        {'id': 3},
        'x',
      ],
      'removed': ['a', 'b', 4],
    })!;
    expect(ids(layout), ['a']);
    expect(layout.removed, {'b'});
  });
}
