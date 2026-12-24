import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/features/dashboard/layout.dart';

void main() {
  const a = DashboardWidgetOption(id: 'a');
  const b = DashboardWidgetOption(id: 'b', defaultSpan: 6);
  const c = DashboardWidgetOption(id: 'c', defaultSpan: 6);
  const optional = DashboardWidgetOption(id: 'd', shownByDefault: false);
  List<String> places(DashboardLayout layout) => [
    for (final item in layout.placements) '$item',
  ];

  test(
    'new widgets share a row while they fit, unless optional or removed',
    () {
      final layout = DashboardLayout().withAvailable([a, b, c, optional]);
      expect(places(layout), ['a@0+12', 'b@0+6', 'c@6+6']);
      expect(places(DashboardLayout(removed: ['a']).withAvailable([a, b])), [
        'b@0+6',
      ]);
      final added = layout.remove('b').add(optional).add(b).withAvailable([
        a,
        b,
        c,
        optional,
      ]);
      expect(places(added), ['a@0+12', 'c@6+6', 'd@0+12', 'b@0+6']);
      expect(added.removed, isEmpty);
    },
  );

  test('moves, swaps and resizes keep widgets inside the grid', () {
    final layout = DashboardLayout().withAvailable([a, b, c]);
    expect(places(layout.move('c', column: 9, before: 'a')), [
      'c@6+6',
      'a@0+12',
      'b@0+6',
    ]);
    expect(places(layout.move('a', column: 0)), ['b@0+6', 'c@6+6', 'a@0+12']);
    expect(layout.move('missing', column: 0), same(layout));
    expect(places(layout.swap('b', 'c')), ['a@0+12', 'c@0+6', 'b@6+6']);
    expect(places(layout.swap('c', 'a')), ['c@0+6', 'b@0+6', 'a@0+12']);
    expect(places(layout.resize('c', span: 8, height: 10)), [
      'a@0+12',
      'b@0+6',
      'c@4+8x96.0',
    ]);
  });

  test('widgets slide up until they meet the one above', () {
    expect(
      packDashboard([
        (column: 0, span: 6, height: 100),
        (column: 6, span: 6, height: 40),
        (column: 6, span: 3, height: 20),
        (column: 0, span: 12, height: 10),
      ], 8),
      [0, 0, 48, 108],
    );
  });

  test('a dragged widget lands where it rests closest to the pointer', () {
    const others = [
      (column: 0, span: 12, height: 100.0),
      (column: 0, span: 12, height: 100.0),
    ];
    const tile = (column: 0, span: 12, height: 50.0);
    expect(dashboardInsertion(others, tile, -20, 8), 0);
    expect(dashboardInsertion(others, tile, 90, 8), 1);
    expect(dashboardInsertion(others, tile, 900, 8), 2);
    // Free columns need nobody to move.
    expect(
      dashboardInsertion(
        [(column: 0, span: 6, height: 100.0)],
        (column: 6, span: 6, height: 50.0),
        0,
        8,
      ),
      1,
    );
  });

  test('round trips and retains widgets that are not available now', () {
    final layout = DashboardLayout(
      placements: const [
        DashboardPlacement('queue:gone', column: 2, span: 4, height: 200),
      ],
    ).withAvailable([a, b]).remove('b').resize('a', span: 7);
    final restored = DashboardLayout.fromStored(layout.toStored())!;
    expect(restored.placements, layout.placements);
    expect(places(restored), ['queue:gone@2+4x200.0', 'a@0+7']);
    expect(restored.removed, {'b'});
  });

  test('malformed layouts select defaults, drop entries or reset a size', () {
    expect(DashboardLayout.fromStored(null), isNull);
    expect(DashboardLayout.fromStored({'widgets': 'x'}), isNull);
    final layout = DashboardLayout.fromStored({
      'widgets': [
        {'id': 'c', 'column': 9, 'span': 6},
        {'id': 'b', 'width': 'half'},
        {'id': 'a', 'column': 0, 'span': 12, 'height': 'tall'},
        {'id': 'a'},
        {'id': 3},
        'x',
      ],
      'removed': ['a', 'd', 4],
    })!;
    expect(places(layout.withAvailable([a, b, c])), [
      'c@0+6',
      'b@6+6',
      'a@0+12',
    ]);
    expect(layout.removed, {'d'});
  });
}
