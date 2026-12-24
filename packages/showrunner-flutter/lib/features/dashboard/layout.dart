import 'dart:math' as math;

import '../../schema/json.dart';

/// Home is a grid of this many columns.
const dashboardColumns = 12;

/// One widget that may appear on Home.
final class DashboardWidgetOption {
  const DashboardWidgetOption({
    required this.id,
    this.defaultSpan = dashboardColumns,
    this.shownByDefault = true,
  });

  final String id;

  /// Width in columns until the user resizes the widget.
  final int defaultSpan;
  final bool shownByDefault;
}

/// Where a widget sits. Widgets slide up until they meet the one above, so a
/// vertical position is never stored.
final class DashboardPlacement {
  const DashboardPlacement(
    this.id, {
    required this.column,
    required this.span,
    this.height,
  });

  /// A widget whose place is chosen by [DashboardLayout.withAvailable].
  const DashboardPlacement.unplaced(this.id)
    : column = 0,
      span = 0,
      height = null;

  final String id;
  final int column;
  final int span;

  /// Null fits the content.
  final double? height;

  bool get isPlaced => span > 0;

  @override
  bool operator ==(Object other) =>
      other is DashboardPlacement &&
      other.id == id &&
      other.column == column &&
      other.span == span &&
      other.height == height;

  @override
  int get hashCode => Object.hash(id, column, span, height);

  @override
  String toString() => '$id@$column+$span${height == null ? '' : 'x$height'}';
}

/// The user's arrangement of Home widgets, in reading order.
///
/// Placements of widgets that are currently unavailable (a deleted queue, or a
/// provider that did not load) are retained so they return to the same place.
/// Widgets introduced later appear at the end unless the user removed them.
final class DashboardLayout {
  DashboardLayout({
    Iterable<DashboardPlacement> placements = const [],
    Iterable<String> removed = const [],
  }) : placements = List.unmodifiable(placements),
       removed = Set.unmodifiable(removed);

  static const minHeight = 96.0, maxHeight = 1600.0;

  final List<DashboardPlacement> placements;
  final Set<String> removed;

  /// Returns null for anything that is not a layout, which selects defaults.
  /// A widget without a usable size keeps its order and gets its default size.
  static DashboardLayout? fromStored(Object? stored) {
    if (stored is! Map) return null;
    final widgets = stored['widgets'], removed = stored['removed'];
    if (widgets is! List || removed is! List) return null;
    final seen = <String>{};
    return DashboardLayout(
      placements: [
        for (final item in widgets)
          if (item is Map)
            if (item['id'] case final String id when seen.add(id))
              switch ((item['column'], item['span'])) {
                (final int column, final int span)
                    when column >= 0 &&
                        span > 0 &&
                        column + span <= dashboardColumns =>
                  DashboardPlacement(
                    id,
                    column: column,
                    span: span,
                    height: switch (item['height']) {
                      final num height when height.isFinite =>
                        height.toDouble().clamp(minHeight, maxHeight),
                      _ => null,
                    },
                  ),
                _ => DashboardPlacement.unplaced(id),
              },
      ],
      removed: removed.whereType<String>().where((id) => !seen.contains(id)),
    );
  }

  JsonMap toStored() => {
    'widgets': [
      for (final item in placements)
        {
          'id': item.id,
          if (item.isPlaced) ...{'column': item.column, 'span': item.span},
          'height': ?item.height,
        },
    ],
    'removed': removed.toList()..sort(),
  };

  DashboardLayout _with(Iterable<DashboardPlacement> next) =>
      DashboardLayout(placements: next, removed: removed);

  /// Adds widgets the layout has not seen yet and gives every available widget
  /// a place, side by side while they fit.
  DashboardLayout withAvailable(Iterable<DashboardWidgetOption> available) {
    final options = {for (final option in available) option.id: option};
    final known = {for (final item in placements) item.id};
    final next = <DashboardPlacement>[];
    var end = 0;
    for (final item in [
      ...placements,
      for (final option in options.values)
        if (option.shownByDefault &&
            !known.contains(option.id) &&
            !removed.contains(option.id))
          DashboardPlacement.unplaced(option.id),
    ]) {
      final option = options[item.id];
      if (item.isPlaced || option == null) {
        next.add(item);
        if (option != null) end = item.column + item.span;
        continue;
      }
      final span = option.defaultSpan;
      final column = end + span <= dashboardColumns ? end : 0;
      next.add(DashboardPlacement(item.id, column: column, span: span));
      end = column + span;
    }
    return _with(next);
  }

  DashboardLayout add(DashboardWidgetOption option) => DashboardLayout(
    placements: [
      ...placements.where((item) => item.id != option.id),
      DashboardPlacement.unplaced(option.id),
    ],
    removed: removed.where((id) => id != option.id),
  );

  DashboardLayout remove(String id) => DashboardLayout(
    placements: placements.where((item) => item.id != id),
    removed: {...removed, id},
  );

  /// Puts [id] in [column], ahead of [before] or after everything else.
  DashboardLayout move(String id, {required int column, String? before}) {
    final item = placements.where((item) => item.id == id).firstOrNull;
    if (item == null || before == id) return this;
    final next = [...placements.where((item) => item.id != id)];
    final index = next.indexWhere((item) => item.id == before);
    next.insert(
      index < 0 ? next.length : index,
      DashboardPlacement(
        id,
        column: column.clamp(0, dashboardColumns - item.span),
        span: item.span,
        height: item.height,
      ),
    );
    return _with(next);
  }

  /// Exchanges the places of two widgets, each keeping its own size.
  DashboardLayout swap(String a, String b) {
    final from = placements.indexWhere((item) => item.id == a);
    final to = placements.indexWhere((item) => item.id == b);
    if (from < 0 || to < 0 || from == to) return this;
    final next = [...placements];
    DashboardPlacement at(DashboardPlacement item, int column) =>
        DashboardPlacement(
          item.id,
          column: math.min(column, dashboardColumns - item.span),
          span: item.span,
          height: item.height,
        );
    next[to] = at(placements[from], placements[to].column);
    next[from] = at(placements[to], placements[from].column);
    return _with(next);
  }

  /// Changes a widget's size; a null [height] fits its content.
  DashboardLayout resize(String id, {required int span, double? height}) =>
      _with([
        for (final item in placements)
          item.id != id
              ? item
              : DashboardPlacement(
                  id,
                  column: math.min(item.column, dashboardColumns - span),
                  span: span,
                  height: height?.clamp(minHeight, maxHeight),
                ),
      ]);
}

/// The part of the grid a widget covers.
typedef DashboardTile = ({int column, int span, double height});

/// Slides [tiles] up in order and returns the top of each one.
List<double> packDashboard(Iterable<DashboardTile> tiles, double spacing) {
  final bottoms = List.filled(dashboardColumns, 0.0);
  return [
    for (final (:column, :span, :height) in tiles)
      () {
        final top = bottoms.skip(column).take(span).reduce(math.max);
        bottoms.fillRange(column, column + span, top + height + spacing);
        return top;
      }(),
  ];
}

/// The index among [others] at which [tile] comes to rest closest to [top].
/// Later indexes win ties, which moves fewer widgets out of the way.
int dashboardInsertion(
  List<DashboardTile> others,
  DashboardTile tile,
  double top,
  double spacing,
) {
  var best = others.length;
  var distance = double.infinity;
  for (var index = others.length; index >= 0; index--) {
    final tops = packDashboard([
      ...others.take(index),
      tile,
      ...others.skip(index),
    ], spacing);
    final candidate = (tops[index] - top).abs();
    if (candidate < distance - .5) {
      best = index;
      distance = candidate;
    }
  }
  return best;
}
