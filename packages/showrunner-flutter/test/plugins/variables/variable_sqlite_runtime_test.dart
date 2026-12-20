import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/plugin_data_store.dart';
import 'package:showrunner_flutter/persistence/resource_repository.dart';
import 'package:showrunner_flutter/plugins/variables/runtime.dart';
import 'package:showrunner_flutter/schema/identifiers.dart';
import 'package:showrunner_flutter/schema/resource.dart';

void main() {
  test(
    'DartVariableRuntime persists values to SQLite PluginDataStore and migrates legacy resource state',
    () async {
      final root = await Directory.systemTemp.createTemp('var-sqlite-runtime-');
      addTearDown(() => root.delete(recursive: true));

      final varsDir = Directory('${root.path}/variables');
      final repo = ResourceRepository(varsDir);
      await repo.save(
        const ResourceData(
          id: 'deaths',
          config: {
            'name': 'Deaths',
            'type': 'number',
            'defaultValue': 0,
            'persistent': true,
          },
          state: {'value': 7},
        ),
      );

      final store = SqlitePluginDataStore(root);
      addTearDown(store.close);
      final runtime = DartVariableRuntime(
        directory: varsDir,
        repository: repo,
        valueStore: store.forPlugin(const PluginId('variables')),
      );
      await runtime.load();
      expect(runtime.valueOf('deaths'), 7);

      await runtime.offsetValue('deaths', 3);
      expect(runtime.valueOf('deaths'), 10);
      await runtime.close();

      // Resource file was not rewritten; new value lives in SQLite.
      final diskResource = await repo.load('deaths');
      expect(diskResource?.state['value'], 7);
      expect(
        await store
            .forPlugin(const PluginId('variables'))
            .get('deaths', namespace: 'values'),
        10,
      );

      final reopened = DartVariableRuntime(
        directory: varsDir,
        repository: repo,
        valueStore: store.forPlugin(const PluginId('variables')),
      );
      await reopened.load();
      expect(reopened.valueOf('deaths'), 10);
      await reopened.close();
    },
  );
}
