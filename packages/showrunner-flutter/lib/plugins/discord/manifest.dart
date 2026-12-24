import 'dart:convert';
import 'dart:io';

import '../../services/provider_http_policy.dart';
import '../runtime/provider_operation_policy.dart';
import '../../schema/data_input.dart';
import '../../runtime/expression.dart';
import 'resources.dart';
import '../registry/plugin_contract.dart';
import 'contracts.dart';

typedef DiscordRequest =
    Future<RuntimeMap> Function(String url, RuntimeMap body);
typedef DiscordFileRequest =
    Future<RuntimeMap> Function(
      String url,
      RuntimeMap body,
      List<String> files,
    );
typedef DiscordWebhookResolver = Future<RuntimeMap?> Function(String id);

final class DiscordTransport {
  const DiscordTransport(this.request, {this.requestWithFiles});

  final DiscordRequest request;
  final DiscordFileRequest? requestWithFiles;
}

final class DiscordHttpTransport {
  const DiscordHttpTransport();

  Future<RuntimeMap> request(String url, RuntimeMap body) async {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      throw ArgumentError('Discord webhook URL must use HTTP or HTTPS.');
    }
    return _sendDiscord((client) async {
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      return request..write(jsonEncode(body));
    });
  }

  Future<RuntimeMap> requestWithFiles(
    String url,
    RuntimeMap body,
    List<String> files,
  ) async {
    final uri = Uri.parse(url);
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      throw ArgumentError('Discord webhook URL must use HTTP or HTTPS.');
    }

    final attachments = <({String name, List<int> bytes})>[];
    for (final path in files) {
      final file = File(path);
      if (!await file.exists()) {
        throw FileSystemException('Discord attachment does not exist.', path);
      }
      attachments.add((
        name: _attachmentName(path),
        bytes: await file.readAsBytes(),
      ));
    }

    final boundary =
        '----ShowRunnerDiscord${DateTime.now().microsecondsSinceEpoch}';
    return _sendDiscord((client) async {
      final request = await client.postUrl(uri);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );

      _writeMultipartField(request, boundary, 'payload_json', jsonEncode(body));
      for (var index = 0; index < attachments.length; index++) {
        final attachment = attachments[index];
        request.write('--$boundary\r\n');
        request.write(
          'Content-Disposition: form-data; name="files[$index]"; '
          'filename="${attachment.name}"\r\n',
        );
        request.write('Content-Type: application/octet-stream\r\n\r\n');
        request.add(attachment.bytes);
        request.write('\r\n');
      }
      return request..write('--$boundary--\r\n');
    }, timeout: const Duration(minutes: 2));
  }
}

void _writeMultipartField(
  HttpClientRequest request,
  String boundary,
  String name,
  String value,
) {
  request.write('--$boundary\r\n');
  request.write('Content-Disposition: form-data; name="$name"\r\n\r\n');
  request.write(value);
  request.write('\r\n');
}

String _attachmentName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final name = normalized.substring(normalized.lastIndexOf('/') + 1);
  final safeName = name.replaceAll(RegExp(r'["\r\n]'), '_');
  return safeName.isEmpty ? 'attachment' : safeName;
}

Future<RuntimeMap> _sendDiscord(
  Future<HttpClientRequest> Function(HttpClient client) open, {
  Duration timeout = ProviderOperationPolicy.defaultRequestTimeout,
}) async {
  final (:statusCode, :text) = await sendProviderText(
    label: 'Discord webhook',
    open: open,
    policy: ProviderOperationPolicy(requestTimeout: timeout),
  );
  return {'statusCode': statusCode, if (text.isNotEmpty) 'body': text};
}

const _messageSchema = DartDataInputSchema(
  label: 'Discord message',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Webhook',
      key: 'webhook',
      kind: DartDataInputKind.resource,
      resourceType: ResourceTypeId('DiscordWebhook'),
      required: true,
    ),
    DartDataInputSchema(
      label: 'Message',
      key: 'message',
      kind: DartDataInputKind.multilineText,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Files',
      key: 'files',
      kind: DartDataInputKind.array,
      itemKind: DartDataInputKind.filePath,
    ),
  ],
);

DartPluginManifest createDiscordPlugin({
  DiscordTransport? transport,
  DiscordWebhookResolver? webhookResolver,
}) => DartPluginManifest(
  id: PluginId('discord'),
  name: 'Discord',
  resources: discordResourceContracts,
  actions: [
    ActionSpec<DiscordMessageConfig, RuntimeMap>(
      pluginId: PluginId('discord'),
      actionId: ActionId('discordMessage'),
      displayName: 'Send Discord Message',
      configSchema: _messageSchema,
      configCodec: discordMessageConfigCodec,
      invoke: (config, context) => _sendDiscordMessage(
        transport ?? DiscordTransport(DiscordHttpTransport().request),
        config,
        webhookResolver: webhookResolver,
      ),
    ),
  ],
);

Future<RuntimeMap> _sendDiscordMessage(
  DiscordTransport transport,
  DiscordMessageConfig config, {
  DiscordWebhookResolver? webhookResolver,
}) async {
  final message = config.message ?? '';
  final webhookReference = config.webhook;
  final webhook = webhookReference is String && webhookResolver != null
      ? await webhookResolver(webhookReference)
      : webhookReference;
  final url = webhook is Map
      ? webhook['webhookUrl']?.toString().trim()
      : config.webhookUrl?.trim();
  if (url == null || url.isEmpty) {
    return {'sent': false, 'reason': 'Webhook unconfigured'};
  }
  if (message.trim().isEmpty) {
    return {'sent': false, 'reason': 'Message is empty'};
  }
  final body = <String, dynamic>{
    'content': message,
    if (config.username != null) 'username': config.username,
    if (config.avatarUrl != null) 'avatar_url': config.avatarUrl,
    if (config.tts != null) 'tts': config.tts == true,
  };
  final files = config.files ?? const <String>[];
  final response = files.isEmpty
      ? await transport.request(url, body)
      : transport.requestWithFiles == null
      ? throw UnsupportedError(
          'This Discord transport does not support file attachments.',
        )
      : await transport.requestWithFiles!(url, body, files);
  return {
    'sent': true,
    'message': message,
    if (files.isNotEmpty) 'files': files,
    if (response['statusCode'] != null) 'statusCode': response['statusCode'],
  };
}
