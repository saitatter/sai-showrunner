import '../../runtime/expression.dart';
import '../../schema/data_input.dart';
import '../../services/plugin_event_hub.dart';
import '../registry/plugin_contract.dart';
import 'resources.dart';

const _updateButtonSchema = DartDataInputSchema(
  label: 'Update dashboard button',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Dashboard ID',
      key: 'dashboardId',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Button ID',
      key: 'buttonId',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Label',
      key: 'label',
      kind: DartDataInputKind.text,
    ),
    DartDataInputSchema(
      label: 'Color',
      key: 'color',
      kind: DartDataInputKind.color,
    ),
    DartDataInputSchema(
      label: 'Enabled',
      key: 'enabled',
      kind: DartDataInputKind.boolean,
    ),
  ],
);

DartPluginManifest createDashboardPlugin({DartPluginEventHub? eventHub}) =>
    DartPluginManifest(
      id: PluginId('dashboards'),
      name: 'Dashboards',
      resources: dashboardsResourceContracts,
      actions: [
        ActionSpec<RuntimeMap, RuntimeMap>(
          pluginId: const PluginId('dashboards'),
          actionId: const ActionId('updateButton'),
          displayName: 'Update Dashboard Button',
          configSchema: _updateButtonSchema,
          invoke: (config, _) async {
            final payload = <String, dynamic>{
              'dashboardId': '${config['dashboardId'] ?? ''}'.trim(),
              'buttonId': '${config['buttonId'] ?? ''}'.trim(),
              if (config.containsKey('label')) 'label': config['label'],
              if (config.containsKey('color')) 'color': config['color'],
              if (config.containsKey('enabled'))
                'enabled': config['enabled'] == true,
            };
            eventHub?.emit('dashboardButtonUpdated', payload);
            return {'updated': true, ...payload};
          },
        ),
      ],
    );

final dashboardPlugin = createDashboardPlugin();
