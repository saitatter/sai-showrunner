part of '../actions.dart';

List<DartActionContract> _obsSceneActions(
  ObsTransport transport,
  List<String> previousScenes,
) => [
  ActionSpec<ObsSceneConfig, Object?>(
    pluginId: PluginId('obs'),
    actionId: ActionId('scene'),
    displayName: 'Change Scene',
    configSchema: const DartDataInputSchema(
      label: 'Scene configuration',
      kind: DartDataInputKind.object,
      fields: [
        DartDataInputSchema(
          label: 'Scene',
          key: 'scene',
          kind: DartDataInputKind.text,
          required: true,
        ),
      ],
    ),
    configCodec: obsSceneConfigCodec,
    invoke: (config, context) async {
      final scene = config.scene;
      if (scene == null || scene.isEmpty) return null;
      final current = await transport.call('GetCurrentProgramScene', {});
      final currentScene = current['currentProgramSceneName']?.toString();
      if (currentScene != null &&
          currentScene.isNotEmpty &&
          currentScene != scene) {
        previousScenes.add(currentScene);
      }
      await transport.call('SetCurrentProgramScene', {'sceneName': scene});
      return null;
    },
  ),
  ActionSpec<ObsEmptyConfig, Object?>(
    pluginId: PluginId('obs'),
    actionId: ActionId('prevScene'),
    displayName: 'Return to Previous Scene',
    configSchema: _emptyConfigSchema,
    configCodec: obsEmptyConfigCodec,
    invoke: (config, context) async {
      if (previousScenes.isEmpty) return null;
      final scene = previousScenes.removeLast();
      await transport.call('SetCurrentProgramScene', {'sceneName': scene});
      return {'scene': scene};
    },
  ),
  ActionSpec<ObsEmptyConfig, RuntimeMap>(
    pluginId: PluginId('obs'),
    actionId: ActionId('getCurrentScene'),
    displayName: 'Get Current Scene',
    configSchema: _emptyConfigSchema,
    configCodec: obsEmptyConfigCodec,
    invoke: (config, context) async {
      final response = await transport.call('GetCurrentProgramScene', {});
      return {'scene': response['currentProgramSceneName']};
    },
  ),
  ActionSpec<ObsEmptyConfig, RuntimeMap>(
    pluginId: PluginId('obs'),
    actionId: ActionId('getSceneList'),
    displayName: 'Get Scene List',
    configSchema: _emptyConfigSchema,
    configCodec: obsEmptyConfigCodec,
    invoke: (config, context) async {
      final response = await transport.call('GetSceneList', {});
      final rawScenes = response['scenes'] as List? ?? const [];
      return {
        'currentScene': response['currentProgramSceneName'],
        'previewScene': response['currentPreviewSceneName'],
        'scenes': [
          for (final item in rawScenes)
            if (item is Map && item['sceneName'] != null)
              '${item['sceneName']}',
        ],
      };
    },
  ),
  ActionSpec<ObsSceneConfig, Object?>(
    pluginId: PluginId('obs'),
    actionId: ActionId('setPreviewScene'),
    displayName: 'Set Preview Scene',
    configSchema: const DartDataInputSchema(
      label: 'Preview scene configuration',
      kind: DartDataInputKind.object,
      fields: [
        DartDataInputSchema(
          label: 'Scene',
          key: 'scene',
          kind: DartDataInputKind.text,
          required: true,
        ),
      ],
    ),
    configCodec: obsSceneConfigCodec,
    invoke: (config, context) async {
      final scene = config.scene;
      if (scene == null || scene.isEmpty) return null;
      await transport.call('SetCurrentPreviewScene', {'sceneName': scene});
      return {'scene': scene};
    },
  ),
];
