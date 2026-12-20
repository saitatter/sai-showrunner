import '../../persistence/plugin_data_store.dart';
import '../../services/plugin_event_hub.dart';
import '../registry/plugin_module.dart';
import '../registry/plugin_registration.dart';
import '../registry/plugin_registry.dart';
import 'manifest.dart';

final _quotesContribution =
    FirstPartyPluginContribution<
      ({ScopedPluginDataStore? store, DartPluginEventHub? eventHub})
    >(
      id: const PluginId('quotes'),
      createModule: (context) => ManifestDartPluginModule(
        createQuotesPlugin(store: context.store, eventHub: context.eventHub),
      ),
    );

void registerConfiguredQuotes(
  DartPluginRegistry registry, {
  ScopedPluginDataStore? store,
  required DartPluginEventHub? eventHub,
}) {
  registry.registerModules([
    _quotesContribution.create((store: store, eventHub: eventHub)),
  ]);
}

void registerDefaultQuotes(
  DartPluginRegistry registry, {
  required DartPluginEventHub? eventHub,
}) {
  registry.registerModules([
    _quotesContribution.create((store: null, eventHub: eventHub)),
  ]);
}
