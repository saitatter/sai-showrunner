import '../../schema/json.dart';

enum DashboardWidgetWidth { half, full }

/// One widget that may appear on Home.
final class DashboardWidgetOption {
  const DashboardWidgetOption({
    required this.id,
    this.defaultWidth = DashboardWidgetWidth.full,
    this.shownByDefault = true,
  });

  final String id;
  final DashboardWidgetWidth defaultWidth;
  final bool shownByDefault;
}

final class DashboardPlacement {
  const DashboardPlacement(this.id, this.width);

  final String id;
  final DashboardWidgetWidth width;

  @override
  bool operator ==(Object other) =>
      other is DashboardPlacement && other.id == id && other.width == width;

  @override
  int get hashCode => Object.hash(id, width);
}

/// The user's arrangement of Home widgets.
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

  final List<DashboardPlacement> placements;
  final Set<String> removed;

  /// Returns null for anything that is not a layout, which selects defaults.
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
              DashboardPlacement(
                id,
                item['width'] == DashboardWidgetWidth.half.name
                    ? DashboardWidgetWidth.half
                    : DashboardWidgetWidth.full,
              ),
      ],
      removed: removed.whereType<String>().where((id) => !seen.contains(id)),
    );
  }

  JsonMap toStored() => {
    'widgets': [
      for (final item in placements) {'id': item.id, 'width': item.width.name},
    ],
    'removed': removed.toList()..sort(),
  };

  /// Adds widgets the layout has not seen yet.
  DashboardLayout withAvailable(Iterable<DashboardWidgetOption> available) {
    final placed = {for (final item in placements) item.id};
    return DashboardLayout(
      placements: [
        ...placements,
        for (final option in available)
          if (option.shownByDefault &&
              !placed.contains(option.id) &&
              !removed.contains(option.id))
            DashboardPlacement(option.id, option.defaultWidth),
      ],
      removed: removed,
    );
  }

  DashboardLayout add(DashboardWidgetOption option) => DashboardLayout(
    placements: [
      ...placements.where((item) => item.id != option.id),
      DashboardPlacement(option.id, option.defaultWidth),
    ],
    removed: removed.where((id) => id != option.id),
  );

  DashboardLayout remove(String id) => DashboardLayout(
    placements: placements.where((item) => item.id != id),
    removed: {...removed, id},
  );

  /// Moves [id] into the position of [target], shifting the widgets between.
  DashboardLayout moveTo(String id, String target) {
    final from = placements.indexWhere((item) => item.id == id);
    final to = placements.indexWhere((item) => item.id == target);
    if (from < 0 || to < 0 || from == to) return this;
    final next = [...placements];
    next.insert(to, next.removeAt(from));
    return DashboardLayout(placements: next, removed: removed);
  }

  DashboardLayout toggleWidth(String id) => DashboardLayout(
    placements: [
      for (final item in placements)
        item.id != id
            ? item
            : DashboardPlacement(
                id,
                item.width == DashboardWidgetWidth.half
                    ? DashboardWidgetWidth.full
                    : DashboardWidgetWidth.half,
              ),
    ],
    removed: removed,
  );
}
