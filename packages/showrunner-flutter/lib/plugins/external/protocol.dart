import '../../runtime/expression.dart';
import '../../schema/data_input.dart';
import '../../schema/identifiers.dart';

const externalPluginProtocolVersion = 1;

final class ExternalPluginActionDeclaration {
  const ExternalPluginActionDeclaration({
    required this.id,
    required this.displayName,
    this.configFields = const [],
  });

  factory ExternalPluginActionDeclaration.fromJson(RuntimeMap json) =>
      ExternalPluginActionDeclaration(
        id: _requiredId(json['id'], 'action.id'),
        displayName: _requiredId(json['displayName'], 'action.displayName'),
        configFields: (json['configFields'] as List? ?? const [])
            .map((f) => _parseFieldSchema(Map<String, dynamic>.from(f as Map)))
            .toList(),
      );

  final String id;
  final String displayName;
  final List<DartDataInputSchema> configFields;
}

final class ExternalPluginTriggerDeclaration {
  const ExternalPluginTriggerDeclaration({
    required this.id,
    required this.displayName,
  });

  factory ExternalPluginTriggerDeclaration.fromJson(RuntimeMap json) =>
      ExternalPluginTriggerDeclaration(
        id: _requiredId(json['id'], 'trigger.id'),
        displayName: _requiredId(json['displayName'], 'trigger.displayName'),
      );

  final String id;
  final String displayName;
}

/// Serializable ADR-003 external plugin wire manifest.
final class ExternalPluginManifest {
  const ExternalPluginManifest({
    required this.protocolVersion,
    required this.pluginId,
    required this.displayName,
    required this.version,
    this.actions = const [],
    this.triggers = const [],
    this.permissions = const {},
  });

  factory ExternalPluginManifest.fromJson(RuntimeMap json) {
    final protocol = json['protocolVersion'];
    if (protocol != externalPluginProtocolVersion) {
      throw FormatException(
        'Unsupported external plugin protocol version: $protocol.',
      );
    }
    return ExternalPluginManifest(
      protocolVersion: protocol as int,
      pluginId: PluginId(_requiredId(json['pluginId'], 'pluginId')),
      displayName: _requiredId(json['displayName'], 'displayName'),
      version: _requiredId(json['version'], 'version'),
      actions: (json['actions'] as List? ?? const [])
          .map(
            (a) => ExternalPluginActionDeclaration.fromJson(
              Map<String, dynamic>.from(a as Map),
            ),
          )
          .toList(),
      triggers: (json['triggers'] as List? ?? const [])
          .map(
            (t) => ExternalPluginTriggerDeclaration.fromJson(
              Map<String, dynamic>.from(t as Map),
            ),
          )
          .toList(),
      permissions: Set.unmodifiable(
        (json['permissions'] as List? ?? const []).map((p) => '$p'),
      ),
    );
  }

  final int protocolVersion;
  final PluginId pluginId;
  final String displayName;
  final String version;
  final List<ExternalPluginActionDeclaration> actions;
  final List<ExternalPluginTriggerDeclaration> triggers;
  final Set<String> permissions;
}

final class ExternalPluginRpcRequest {
  const ExternalPluginRpcRequest({
    required this.id,
    required this.method,
    this.params = const {},
  });

  final String id;
  final String method;
  final RuntimeMap params;

  RuntimeMap toJson() => {
    'protocolVersion': externalPluginProtocolVersion,
    'id': id,
    'method': method,
    'params': params,
  };
}

final class ExternalPluginTriggerEvent {
  const ExternalPluginTriggerEvent({
    required this.triggerId,
    required this.payload,
  });

  final String triggerId;
  final RuntimeMap payload;
}

typedef ExternalPluginHostHandler =
    Future<Object?> Function(String method, RuntimeMap params);

/// Abstract out-of-process IPC boundary for ADR-003 external plugins.
abstract interface class ExternalPluginTransport {
  Stream<ExternalPluginTriggerEvent> get triggerEvents;

  void onHostRequest(ExternalPluginHostHandler handler);

  Future<RuntimeMap> request(
    String method,
    RuntimeMap params, {
    Duration timeout = const Duration(seconds: 15),
  });

  Future<void> close();
}

String _requiredId(Object? raw, String field) {
  final value = raw?.toString().trim() ?? '';
  if (value.isEmpty) throw FormatException('Missing required field: $field.');
  return value;
}

DartDataInputSchema _parseFieldSchema(RuntimeMap json) {
  final key = _requiredId(json['key'], 'field.key');
  final label = _requiredId(json['label'], 'field.label');
  final kind = switch (json['kind']?.toString()) {
    'number' => DartDataInputKind.number,
    'boolean' => DartDataInputKind.boolean,
    'multilineText' => DartDataInputKind.multilineText,
    _ => DartDataInputKind.text,
  };
  return DartDataInputSchema(
    label: label,
    key: key,
    kind: kind,
    required: json['required'] == true,
    defaultValue: json['defaultValue'],
  );
}
