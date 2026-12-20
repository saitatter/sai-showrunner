import 'dart:convert';
import 'dart:io';

import '../schema/identifiers.dart';
import 'managed_sqlite_store.dart';

const _pluginDataApplicationId = 1397769284; // SPDD
const _pluginDataOwner = 'showrunner-plugin-data-v1\n';
const _maxKeyLength = 128;
const _maxNamespaceLength = 64;
const _maxSerializedBytes = 256 * 1024;

/// Scoped persistent key-value storage bound to a single plugin identity.
///
/// Plugins cannot access keys belonging to other plugins. Values must be
/// JSON-serializable with finite numbers.
abstract interface class ScopedPluginDataStore {
  PluginId get pluginId;

  Future<Object?> get(String key, {String namespace = 'default'});

  Future<void> set(String key, Object? value, {String namespace = 'default'});

  Future<bool> delete(String key, {String namespace = 'default'});

  Future<Map<String, Object?>> getAll({String namespace = 'default'});

  Future<List<String>> listKeys({String namespace = 'default'});

  Future<void> clear({String? namespace});

  Future<num> increment(
    String key,
    num delta, {
    String namespace = 'default',
    num initial = 0,
  });
}

/// Host-owned persistent data store for plugins, partitioned by [PluginId].
abstract interface class PluginDataStore {
  ScopedPluginDataStore forPlugin(PluginId pluginId);

  Future<void> close();
}

String _validateSegment(String value, int maxLength, String fieldName) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || trimmed != value || trimmed.length > maxLength) {
    throw FormatException('Invalid plugin data $fieldName.');
  }
  return trimmed;
}

void _assertFiniteJsonValue(Object? value) {
  if (value == null || value is bool || value is String) return;
  if (value is num) {
    if (!value.isFinite) {
      throw const FormatException('Plugin data numbers must be finite.');
    }
    return;
  }
  if (value is List) {
    for (final entry in value) {
      _assertFiniteJsonValue(entry);
    }
    return;
  }
  if (value is Map) {
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw const FormatException('Plugin data map keys must be strings.');
      }
      _assertFiniteJsonValue(entry.value);
    }
    return;
  }
  throw FormatException(
    'Unsupported plugin data value type: ${value.runtimeType}.',
  );
}

String _encodePluginValue(Object? value) {
  _assertFiniteJsonValue(value);
  final encoded = jsonEncode(value);
  if (utf8.encode(encoded).length > _maxSerializedBytes) {
    throw const FormatException('Plugin data value exceeds size limit.');
  }
  return encoded;
}

/// Transactional SQLite implementation of [PluginDataStore] stored in
/// `state/plugin-data.sqlite`.
final class SqlitePluginDataStore implements PluginDataStore {
  SqlitePluginDataStore(Directory directory)
    : _store = ManagedSqliteStore(
        directory: directory,
        pathSegments: const ['state', 'plugin-data.sqlite'],
        ownerMarkerSegments: const ['state', 'plugin-data.sqlite-owner'],
        ownerMarkerContent: _pluginDataOwner,
        transactionId: 'plugin-data-init',
        applicationId: _pluginDataApplicationId,
        schemaVersion: 1,
        label: 'Plugin data',
        onCreateSchema: (tx) async {
          await tx.execute(
            'CREATE TABLE plugin_kv ('
            'plugin_id TEXT NOT NULL, '
            'namespace TEXT NOT NULL, '
            'key TEXT NOT NULL, '
            'value_json TEXT NOT NULL, '
            'updated_at INTEGER NOT NULL, '
            'PRIMARY KEY(plugin_id, namespace, key)'
            ')',
          );
          await tx.execute(
            'CREATE INDEX idx_plugin_kv_scope ON plugin_kv(plugin_id, namespace)',
          );
        },
      );

  final ManagedSqliteStore _store;

  @override
  ScopedPluginDataStore forPlugin(PluginId pluginId) =>
      _ScopedSqlitePluginDataStore(_store, pluginId);

  @override
  Future<void> close() => _store.close();
}

final class _ScopedSqlitePluginDataStore implements ScopedPluginDataStore {
  _ScopedSqlitePluginDataStore(this._store, this.pluginId);

  final ManagedSqliteStore _store;

  @override
  final PluginId pluginId;

  @override
  Future<Object?> get(String key, {String namespace = 'default'}) async {
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final validKey = _validateSegment(key, _maxKeyLength, 'key');
    return _store.run(
      (db) => db.readTransaction((tx) async {
        final row = await tx.getOptional(
          'SELECT value_json FROM plugin_kv WHERE plugin_id = ? AND namespace = ? AND key = ?',
          [pluginId.value, validNs, validKey],
        );
        if (row == null) return null;
        return jsonDecode(row['value_json'] as String);
      }),
    );
  }

  @override
  Future<void> set(
    String key,
    Object? value, {
    String namespace = 'default',
  }) async {
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final validKey = _validateSegment(key, _maxKeyLength, 'key');
    final encoded = _encodePluginValue(value);
    final now = DateTime.now().millisecondsSinceEpoch;
    return _store.run(
      (db) => db.writeTransaction((tx) async {
        await tx.execute(
          'INSERT INTO plugin_kv (plugin_id, namespace, key, value_json, updated_at) '
          'VALUES (?, ?, ?, ?, ?) '
          'ON CONFLICT(plugin_id, namespace, key) '
          'DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at',
          [pluginId.value, validNs, validKey, encoded, now],
        );
      }),
    );
  }

  @override
  Future<bool> delete(String key, {String namespace = 'default'}) async {
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final validKey = _validateSegment(key, _maxKeyLength, 'key');
    return _store.run(
      (db) => db.writeTransaction((tx) async {
        final existing = await tx.getOptional(
          'SELECT 1 FROM plugin_kv WHERE plugin_id = ? AND namespace = ? AND key = ?',
          [pluginId.value, validNs, validKey],
        );
        if (existing == null) return false;
        await tx.execute(
          'DELETE FROM plugin_kv WHERE plugin_id = ? AND namespace = ? AND key = ?',
          [pluginId.value, validNs, validKey],
        );
        return true;
      }),
    );
  }

  @override
  Future<Map<String, Object?>> getAll({String namespace = 'default'}) async {
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    return _store.run(
      (db) => db.readTransaction((tx) async {
        final rows = await tx.getAll(
          'SELECT key, value_json FROM plugin_kv WHERE plugin_id = ? AND namespace = ? ORDER BY key ASC',
          [pluginId.value, validNs],
        );
        return {
          for (final row in rows)
            row['key'] as String: jsonDecode(row['value_json'] as String),
        };
      }),
    );
  }

  @override
  Future<List<String>> listKeys({String namespace = 'default'}) async {
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    return _store.run(
      (db) => db.readTransaction((tx) async {
        final rows = await tx.getAll(
          'SELECT key FROM plugin_kv WHERE plugin_id = ? AND namespace = ? ORDER BY key ASC',
          [pluginId.value, validNs],
        );
        return [for (final row in rows) row['key'] as String];
      }),
    );
  }

  @override
  Future<void> clear({String? namespace}) async {
    final validNs = namespace == null
        ? null
        : _validateSegment(namespace, _maxNamespaceLength, 'namespace');
    return _store.run(
      (db) => db.writeTransaction((tx) async {
        if (validNs == null) {
          await tx.execute('DELETE FROM plugin_kv WHERE plugin_id = ?', [
            pluginId.value,
          ]);
        } else {
          await tx.execute(
            'DELETE FROM plugin_kv WHERE plugin_id = ? AND namespace = ?',
            [pluginId.value, validNs],
          );
        }
      }),
    );
  }

  @override
  Future<num> increment(
    String key,
    num delta, {
    String namespace = 'default',
    num initial = 0,
  }) async {
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final validKey = _validateSegment(key, _maxKeyLength, 'key');
    if (!delta.isFinite || !initial.isFinite) {
      throw const FormatException('Plugin data numbers must be finite.');
    }
    return _store.run(
      (db) => db.writeTransaction((tx) async {
        final row = await tx.getOptional(
          'SELECT value_json FROM plugin_kv WHERE plugin_id = ? AND namespace = ? AND key = ?',
          [pluginId.value, validNs, validKey],
        );
        final num current;
        if (row == null) {
          current = initial;
        } else {
          final decoded = jsonDecode(row['value_json'] as String);
          if (decoded is! num) {
            throw const FormatException(
              'Cannot increment non-numeric plugin data value.',
            );
          }
          current = decoded;
        }
        final next = current + delta;
        if (!next.isFinite) {
          throw const FormatException('Plugin data numbers must be finite.');
        }
        final now = DateTime.now().millisecondsSinceEpoch;
        await tx.execute(
          'INSERT INTO plugin_kv (plugin_id, namespace, key, value_json, updated_at) '
          'VALUES (?, ?, ?, ?, ?) '
          'ON CONFLICT(plugin_id, namespace, key) '
          'DO UPDATE SET value_json = excluded.value_json, updated_at = excluded.updated_at',
          [pluginId.value, validNs, validKey, jsonEncode(next), now],
        );
        return next;
      }),
    );
  }
}

/// In-memory [PluginDataStore] for unit tests.
final class InMemoryPluginDataStore implements PluginDataStore {
  final Map<String, Map<String, Map<String, String>>> _data = {};
  bool _closed = false;

  @override
  ScopedPluginDataStore forPlugin(PluginId pluginId) =>
      _ScopedInMemoryPluginDataStore(this, pluginId);

  @override
  Future<void> close() async {
    _closed = true;
  }
}

final class _ScopedInMemoryPluginDataStore implements ScopedPluginDataStore {
  _ScopedInMemoryPluginDataStore(this._parent, this.pluginId);

  final InMemoryPluginDataStore _parent;

  @override
  final PluginId pluginId;

  void _requireOpen() {
    if (_parent._closed) throw StateError('Plugin data store is closed.');
  }

  Map<String, String>? _ns(String namespace) =>
      _parent._data[pluginId.value]?[namespace];

  Map<String, String> _ensureNs(String namespace) => _parent._data
      .putIfAbsent(pluginId.value, () => {})
      .putIfAbsent(namespace, () => {});

  @override
  Future<Object?> get(String key, {String namespace = 'default'}) async {
    _requireOpen();
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final validKey = _validateSegment(key, _maxKeyLength, 'key');
    final encoded = _ns(validNs)?[validKey];
    return encoded == null ? null : jsonDecode(encoded);
  }

  @override
  Future<void> set(
    String key,
    Object? value, {
    String namespace = 'default',
  }) async {
    _requireOpen();
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final validKey = _validateSegment(key, _maxKeyLength, 'key');
    _ensureNs(validNs)[validKey] = _encodePluginValue(value);
  }

  @override
  Future<bool> delete(String key, {String namespace = 'default'}) async {
    _requireOpen();
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final validKey = _validateSegment(key, _maxKeyLength, 'key');
    return _ns(validNs)?.remove(validKey) != null;
  }

  @override
  Future<Map<String, Object?>> getAll({String namespace = 'default'}) async {
    _requireOpen();
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final entries = _ns(validNs);
    if (entries == null) return {};
    final keys = entries.keys.toList()..sort();
    return {for (final k in keys) k: jsonDecode(entries[k]!)};
  }

  @override
  Future<List<String>> listKeys({String namespace = 'default'}) async {
    _requireOpen();
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final entries = _ns(validNs);
    if (entries == null) return [];
    return entries.keys.toList()..sort();
  }

  @override
  Future<void> clear({String? namespace}) async {
    _requireOpen();
    if (namespace == null) {
      _parent._data.remove(pluginId.value);
    } else {
      final validNs = _validateSegment(
        namespace,
        _maxNamespaceLength,
        'namespace',
      );
      _parent._data[pluginId.value]?.remove(validNs);
    }
  }

  @override
  Future<num> increment(
    String key,
    num delta, {
    String namespace = 'default',
    num initial = 0,
  }) async {
    _requireOpen();
    final validNs = _validateSegment(
      namespace,
      _maxNamespaceLength,
      'namespace',
    );
    final validKey = _validateSegment(key, _maxKeyLength, 'key');
    if (!delta.isFinite || !initial.isFinite) {
      throw const FormatException('Plugin data numbers must be finite.');
    }
    final map = _ensureNs(validNs);
    final existing = map[validKey];
    final num current;
    if (existing == null) {
      current = initial;
    } else {
      final decoded = jsonDecode(existing);
      if (decoded is! num) {
        throw const FormatException(
          'Cannot increment non-numeric plugin data value.',
        );
      }
      current = decoded;
    }
    final next = current + delta;
    if (!next.isFinite) {
      throw const FormatException('Plugin data numbers must be finite.');
    }
    map[validKey] = jsonEncode(next);
    return next;
  }
}
