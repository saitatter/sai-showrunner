import 'flutter_plugin_ui_contract.dart';
import 'plugin_registry.dart';

/// Flutter-owned contributions are attached to a host registry's lifetime.
/// The runtime registry has no dependency on Widget/BuildContext contracts.
final _stores = Expando<Map<PluginId, DartPluginUiContribution>>();

extension FlutterPluginRegistry on DartPluginRegistry {
  void registerUi(String pluginId, DartPluginUiContribution contribution) {
    if (isClosed) throw StateError('Plugin registry is closing.');
    final id = PluginId(pluginId);
    if (findPlugin(pluginId) == null) {
      throw ArgumentError('Cannot register UI for unknown plugin: $pluginId');
    }
    var store = _stores[this];
    if (store == null) {
      store = <PluginId, DartPluginUiContribution>{};
      final owned = store;
      addCloseCallback(() async => owned.clear());
      _stores[this] = store;
    }
    if (store.containsKey(id)) {
      throw ArgumentError('Plugin UI is registered more than once: $pluginId');
    }
    store[id] = contribution;
  }

  DartPluginUiContribution? uiFor(String pluginId) =>
      uiForId(PluginId(pluginId));
  DartPluginUiContribution? uiForId(PluginId pluginId) =>
      _stores[this]?[pluginId];
}
