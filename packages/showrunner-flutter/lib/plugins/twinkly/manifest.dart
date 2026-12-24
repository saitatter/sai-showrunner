import '../runtime/provider_operation_policy.dart';
import '../../services/provider_http_policy.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../../schema/data_input.dart';
import '../../runtime/expression.dart';
import '../iot/light_color.dart';
import '../registry/plugin_contract.dart';
import 'contracts.dart';

typedef TwinklyRequest =
    Future<RuntimeMap> Function(
      String ip,
      String method,
      String path,
      RuntimeMap query,
      dynamic body,
    );

final class TwinklyTransport {
  const TwinklyTransport(this.request);

  final TwinklyRequest request;
}

final class TwinklyHttpTransport {
  TwinklyHttpTransport({
    Random? random,
    ProviderOperationScope? scope,
    this.policy = const ProviderOperationPolicy(),
  }) : _random = random ?? Random.secure(),
       _scope = scope ?? ProviderOperationScope();
  final ProviderOperationScope _scope;
  final ProviderOperationPolicy policy;
  Future<void> close() => _scope.close();

  final Random _random;
  final Map<String, _TwinklyToken> _tokens = {};

  Future<RuntimeMap> request(
    String ip,
    String method,
    String path,
    RuntimeMap query,
    dynamic body,
  ) async {
    final token = path == '/gestalt' ? null : await _validToken(ip);
    try {
      return await _request(ip, method, path, query, body, token);
    } on HttpException catch (error) {
      if (token != null && error.message.contains('Invalid Token')) {
        _tokens.remove(ip);
        return _request(ip, method, path, query, body, await _authenticate(ip));
      }
      rethrow;
    }
  }

  Future<RuntimeMap> _request(
    String ip,
    String method,
    String path,
    RuntimeMap query,
    dynamic body,
    String? token,
  ) async {
    return runProviderHttp<RuntimeMap>(
      scope: _scope,
      policy: policy,
      send: (client) async {
        final uri = Uri.parse('http://$ip/xled/v1$path').replace(
          queryParameters: {
            ...query.map((key, value) => MapEntry(key, '$value')),
          },
        );
        final request = await client.openUrl(method, uri);
        request.headers.contentType = ContentType.json;
        if (token != null) request.headers.set('X-Auth-Token', token);
        if (body != null) request.write(jsonEncode(body));
        final response = await request.close();
        final text = await readProviderHttpText(response, policy);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw HttpException(
            'Twinkly request failed (${response.statusCode}).',
          );
        }
        if (text.isEmpty) return <String, dynamic>{};
        final decoded = jsonDecode(text);
        return decoded is Map
            ? Map<String, dynamic>.from(decoded)
            : <String, dynamic>{};
      },
    );
  }

  Future<String> _validToken(String ip) async {
    _scope.requireOpen();
    final current = _tokens[ip];
    if (current != null && current.expiresAt.isAfter(DateTime.now())) {
      return current.value;
    }
    return _authenticate(ip);
  }

  Future<String> _authenticate(String ip) async {
    final challengeBytes = List<int>.generate(32, (_) => _random.nextInt(256));
    final login = await _request(ip, 'POST', '/login', const {}, {
      'challenge': base64Encode(challengeBytes),
    }, null);
    final token = login['authentication_token']?.toString().trim() ?? '';
    final response = login['challenge-response']?.toString() ?? '';
    final expiresIn = _int(login['authentication_token_expires_in']) ?? 0;
    if (token.isEmpty || response.isEmpty || expiresIn <= 0) {
      throw const FormatException('Twinkly login response is incomplete.');
    }
    await _request(ip, 'POST', '/verify', const {}, {
      'challenge-response': response,
    }, token);
    _scope.requireOpen();
    _tokens[ip] = _TwinklyToken(
      value: token,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn - 5)),
    );
    return token;
  }
}

final class _TwinklyToken {
  const _TwinklyToken({required this.value, required this.expiresAt});

  final String value;
  final DateTime expiresAt;
}

const _deviceFields = [
  DartDataInputSchema(
    label: 'Device IP',
    key: 'ip',
    kind: DartDataInputKind.text,
    required: true,
  ),
];

const _deviceSchema = DartDataInputSchema(
  label: 'Twinkly device',
  kind: DartDataInputKind.object,
  fields: _deviceFields,
);

const _colorSchema = DartDataInputSchema(
  label: 'Twinkly color',
  kind: DartDataInputKind.object,
  fields: [
    ..._deviceFields,
    DartDataInputSchema(
      label: 'Color',
      key: 'color',
      kind: DartDataInputKind.lightColor,
      required: true,
    ),
  ],
);

const _movieSchema = DartDataInputSchema(
  label: 'Twinkly movie',
  kind: DartDataInputKind.object,
  fields: [
    ..._deviceFields,
    DartDataInputSchema(
      label: 'Movie ID',
      key: 'movieId',
      kind: DartDataInputKind.text,
      required: true,
    ),
  ],
);

DartPluginManifest createTwinklyPlugin(TwinklyTransport transport) =>
    DartPluginManifest(
      id: PluginId('twinkly'),
      name: 'Twinkly',
      settings: const [
        SettingSpec(
          id: SettingId('subnetMask'),
          displayName: 'Subnet Mask',
          defaultValue: '255.255.255.255',
        ),
      ],
      actions: [
        ActionSpec<TwinklyActionConfig, RuntimeMap>(
          pluginId: PluginId('twinkly'),
          actionId: ActionId('getInfo'),
          displayName: 'Get Device Info',
          configSchema: _deviceSchema,
          configCodec: twinklyActionConfigCodec,
          invoke: (config, context) => transport.request(
            _ip(config, context),
            'GET',
            '/gestalt',
            const {},
            null,
          ),
        ),
        ActionSpec<TwinklyActionConfig, RuntimeMap>(
          pluginId: PluginId('twinkly'),
          actionId: ActionId('getMode'),
          displayName: 'Get LED Mode',
          configSchema: _deviceSchema,
          configCodec: twinklyActionConfigCodec,
          invoke: (config, context) => transport.request(
            _ip(config, context),
            'GET',
            '/led/mode',
            const {},
            null,
          ),
        ),
        ActionSpec<TwinklyActionConfig, RuntimeMap>(
          pluginId: PluginId('twinkly'),
          actionId: ActionId('getColor'),
          displayName: 'Get LED Color',
          configSchema: _deviceSchema,
          configCodec: twinklyActionConfigCodec,
          invoke: (config, context) => transport.request(
            _ip(config, context),
            'GET',
            '/led/color',
            const {},
            null,
          ),
        ),
        ActionSpec<TwinklyActionConfig, RuntimeMap>(
          pluginId: PluginId('twinkly'),
          actionId: ActionId('setColor'),
          displayName: 'Set LED Color',
          configSchema: _colorSchema,
          configCodec: twinklyActionConfigCodec,
          invoke: (config, context) => _setColor(transport, config, context),
        ),
        ActionSpec<TwinklyActionConfig, RuntimeMap>(
          pluginId: PluginId('twinkly'),
          actionId: ActionId('turnOff'),
          displayName: 'Turn LEDs Off',
          configSchema: _deviceSchema,
          configCodec: twinklyActionConfigCodec,
          invoke: (config, context) => transport.request(
            _ip(config, context),
            'POST',
            '/led/mode',
            const {},
            {'mode': 'off', 'effect_id': 0},
          ),
        ),
        ActionSpec<TwinklyActionConfig, RuntimeMap>(
          pluginId: PluginId('twinkly'),
          actionId: ActionId('listMovies'),
          displayName: 'List LED Movies',
          configSchema: _deviceSchema,
          configCodec: twinklyActionConfigCodec,
          invoke: (config, context) => transport.request(
            _ip(config, context),
            'GET',
            '/movies',
            const {},
            null,
          ),
        ),
        ActionSpec<TwinklyActionConfig, RuntimeMap>(
          pluginId: PluginId('twinkly'),
          actionId: ActionId('setMovie'),
          displayName: 'Set LED Movie',
          configSchema: _movieSchema,
          configCodec: twinklyActionConfigCodec,
          invoke: (config, context) => _setMovie(transport, config, context),
        ),
        ActionSpec<TwinklyActionConfig, RuntimeMap>(
          pluginId: PluginId('twinkly'),
          actionId: ActionId('movie'),
          displayName: 'Set LED Movie',
          configSchema: _movieSchema,
          configCodec: twinklyActionConfigCodec,
          invoke: (config, context) => _setMovie(transport, config, context),
        ),
      ],
    );

Future<RuntimeMap> _setColor(
  TwinklyTransport transport,
  TwinklyActionConfig config,
  EvaluationContext context,
) async {
  final color = parseLightColor(config.color);
  if (color == null || color.isKelvin) {
    throw ArgumentError('Twinkly requires an hsb(...) color.');
  }
  final ip = _ip(config, context);
  await transport.request(ip, 'POST', '/led/color', const {}, {
    'hue': color.hue!.round(),
    'saturation': (color.saturation!.clamp(0, 100) * 255 / 100).round(),
    'value': (color.brightness.clamp(0, 100) * 255 / 100).round(),
  });
  return transport.request(ip, 'POST', '/led/mode', const {}, {
    'mode': 'color',
    'effect_id': 0,
  });
}

Future<RuntimeMap> _setMovie(
  TwinklyTransport transport,
  TwinklyActionConfig config,
  EvaluationContext context,
) async {
  final ip = _ip(config, context);
  await transport.request(ip, 'POST', '/movies/current', const {}, {
    'id': config.movieId ?? config.movie,
  });
  return transport.request(ip, 'POST', '/led/mode', const {}, {
    'mode': 'movie',
    'effect_id': 0,
  });
}

String _ip(TwinklyActionConfig config, EvaluationContext context) {
  final ip = (config.ip ?? context.contextState['ip'])?.toString().trim() ?? '';
  if (ip.isEmpty) throw ArgumentError('ip is required.');
  return ip;
}

int? _int(Object? value) =>
    value is num ? value.toInt() : int.tryParse('$value');
