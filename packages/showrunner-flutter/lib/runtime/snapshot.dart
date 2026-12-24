import 'dart:collection';

import 'expression.dart';

/// Snapshot JSON-like collections without serializing opaque runtime capabilities.
/// Reject cyclic/excessively nested input visibly instead of overflowing the stack.
/// Collections that are already snapshots are shared instead of copied again.
RuntimeMap freezeRuntimeMap(Map value) => _freeze(value, 0) as RuntimeMap;
Object? _freeze(Object? value, int depth) {
  if (value is _FrozenMap || value is _FrozenList) return value;
  if (depth > 64) {
    throw const FormatException('Runtime snapshot exceeds its nesting limit.');
  }
  if (value is Map) {
    return _FrozenMap({
      for (final entry in value.entries)
        entry.key as String: _freeze(entry.value, depth + 1),
    });
  }
  if (value is List) {
    return _FrozenList([for (final item in value) _freeze(item, depth + 1)]);
  }
  return value;
}

/// Only [_freeze] creates these, over collections nothing else can reach.
final class _FrozenMap extends UnmodifiableMapView<String, Object?> {
  _FrozenMap(super.map);
}

final class _FrozenList extends UnmodifiableListView<Object?> {
  _FrozenList(super.source);
}

Map<String, dynamic> copyRuntimeMap(Map value) =>
    _copy(value, 0) as Map<String, dynamic>;
Object? _copy(Object? value, int depth) {
  if (depth > 64) {
    throw const FormatException('Runtime snapshot exceeds its nesting limit.');
  }
  if (value is Map) {
    return {
      for (final entry in value.entries)
        entry.key as String: _copy(entry.value, depth + 1),
    };
  }
  if (value is List) {
    return value.map((item) => _copy(item, depth + 1)).toList();
  }
  return value;
}
