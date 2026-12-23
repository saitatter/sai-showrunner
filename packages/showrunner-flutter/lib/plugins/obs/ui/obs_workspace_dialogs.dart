import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../components/data_inputs/data_input.dart';
import '../../../components/data_inputs/numeric_input_formatter.dart';
import '../../../runtime/expression.dart';

class ObsTransformDialog extends StatefulWidget {
  const ObsTransformDialog({
    super.key,
    required this.sourceName,
    required this.positionX,
    required this.positionY,
    required this.scaleX,
    required this.scaleY,
    required this.rotation,
  });

  final String sourceName;
  final double positionX;
  final double positionY;
  final double scaleX;
  final double scaleY;
  final double rotation;

  @override
  State<ObsTransformDialog> createState() => _ObsTransformDialogState();
}

class _ObsTransformDialogState extends State<ObsTransformDialog> {
  late final TextEditingController _positionX;
  late final TextEditingController _positionY;
  late final TextEditingController _scaleX;
  late final TextEditingController _scaleY;
  late final TextEditingController _rotation;

  @override
  void initState() {
    super.initState();
    _positionX = TextEditingController(text: '${widget.positionX}');
    _positionY = TextEditingController(text: '${widget.positionY}');
    _scaleX = TextEditingController(text: '${widget.scaleX}');
    _scaleY = TextEditingController(text: '${widget.scaleY}');
    _rotation = TextEditingController(text: '${widget.rotation}');
  }

  @override
  void dispose() {
    _positionX.dispose();
    _positionY.dispose();
    _scaleX.dispose();
    _scaleY.dispose();
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Transform ${widget.sourceName}'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _numberField(_positionX, 'Position X'),
          _numberField(_positionY, 'Position Y'),
          _numberField(_scaleX, 'Scale X'),
          _numberField(_scaleY, 'Scale Y'),
          _numberField(_rotation, 'Rotation'),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Apply')),
    ],
  );

  Widget _numberField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        inputFormatters: const [NumericInputFormatter()],
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      );

  void _save() {
    final values = [
      double.tryParse(_positionX.text),
      double.tryParse(_positionY.text),
      double.tryParse(_scaleX.text),
      double.tryParse(_scaleY.text),
      double.tryParse(_rotation.text),
    ];
    if (values.any((value) => value == null)) return;
    Navigator.pop(context, {
      'position': {'x': values[0], 'y': values[1]},
      'scale': {'x': values[2], 'y': values[3]},
      'rotation': values[4],
    });
  }
}

class ObsInputSettingsDialog extends StatefulWidget {
  const ObsInputSettingsDialog({
    super.key,
    required this.sourceName,
    required this.inputKind,
    required this.settings,
  });

  final String sourceName;
  final String inputKind;
  final RuntimeMap settings;

  @override
  State<ObsInputSettingsDialog> createState() => _ObsInputSettingsDialogState();
}

class _ObsInputSettingsDialogState extends State<ObsInputSettingsDialog> {
  late final TextEditingController _settings;
  late dynamic _structuredSettings;
  String? _error;

  @override
  void initState() {
    super.initState();
    _settings = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(widget.settings),
    );
    _structuredSettings = Map<String, dynamic>.from(widget.settings);
  }

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Edit ${widget.sourceName} settings'),
    content: SizedBox(
      width: 600,
      child: SingleChildScrollView(
        child: _structuredSchema == null
            ? TextField(
                controller: _settings,
                minLines: 10,
                maxLines: 20,
                decoration: InputDecoration(
                  labelText: 'Input settings (JSON object)',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                ),
                keyboardType: TextInputType.multiline,
              )
            : DartDataInput(
                schema: _structuredSchema!,
                value: _structuredSettings,
                onChanged: (value) =>
                    setState(() => _structuredSettings = value),
              ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Apply')),
    ],
  );

  DartDataInputSchema? get _structuredSchema =>
      obsInputSettingsSchemaForKind(widget.inputKind);

  void _save() {
    if (_structuredSchema != null) {
      final value = _structuredSettings;
      if (value is Map) {
        Navigator.pop(context, {
          ...widget.settings,
          ...Map<String, dynamic>.from(value),
        });
      }
      return;
    }
    try {
      final decoded = jsonDecode(_settings.text);
      if (decoded is! Map) {
        throw const FormatException('Settings must be a JSON object.');
      }
      Navigator.pop(context, Map<String, dynamic>.from(decoded));
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    } on Object {
      setState(() => _error = 'Settings must be valid JSON.');
    }
  }
}

DartDataInputSchema? obsInputSettingsSchemaForKind(String inputKind) {
  final fields = switch (inputKind.trim().toLowerCase()) {
    'browser_source' => [
      _textField('URL', 'url', required: true),
      _numberField('Width', 'width', defaultValue: 1920),
      _numberField('Height', 'height', defaultValue: 1080),
      _numberField('FPS', 'fps', defaultValue: 30),
      _textField('Custom CSS', 'css', multiline: true),
      _booleanField('Shutdown source when not visible', 'shutdown'),
      _booleanField(
        'Refresh browser when scene becomes active',
        'restart_when_active',
      ),
    ],
    'text_gdiplus' || 'text_ft2_source' => [
      _textField('Text', 'text', multiline: true),
      _textField('Font face', 'font_face'),
      _numberField('Font size', 'font_size', defaultValue: 32),
      _numberField('Color (ARGB integer)', 'color'),
      _enumerationField('Horizontal alignment', 'align', const [
        'left',
        'center',
        'right',
      ]),
      _enumerationField('Vertical alignment', 'valign', const [
        'top',
        'center',
        'bottom',
      ]),
      _booleanField('Outline', 'outline'),
    ],
    'image_source' => [
      _textField('Image file', 'file', filePath: true),
      _booleanField('Unload image when not visible', 'unload'),
    ],
    'color_source' => [
      _numberField('Color (ARGB integer)', 'color'),
      _numberField('Width', 'width', defaultValue: 1920),
      _numberField('Height', 'height', defaultValue: 1080),
    ],
    'media_source' => [
      _textField('Media file', 'local_file', filePath: true),
      _booleanField('Loop', 'loop'),
      _booleanField('Restart when active', 'restart_on_activate'),
      _booleanField('Close when inactive', 'close_when_inactive'),
      _booleanField('Clear when media ends', 'clear_on_media_end'),
      _numberField('Playback speed (%)', 'speed_percent', defaultValue: 100),
    ],
    'ffmpeg_source' => [
      _textField('Media file or URL', 'local_file', filePath: true),
      _booleanField('Loop', 'loop'),
      _booleanField('Restart when active', 'restart_on_activate'),
      _booleanField('Close when inactive', 'close_when_inactive'),
    ],
    'dshow_input' => [
      _textField('Device', 'device_id'),
      _textField('Resolution', 'resolution'),
      _textField('Frame rate', 'frame_rate'),
    ],
    'wasapi_input_capture' ||
    'wasapi_output_capture' ||
    'wasapi_process_output_capture' => [
      _textField('Device', 'device_id'),
      _booleanField('Use device timing', 'use_device_timing'),
    ],
    'window_capture' => [
      _textField('Window', 'window'),
      _textField('Window match priority', 'priority'),
      _booleanField('Capture cursor', 'capture_cursor'),
      _booleanField('Client area only', 'client_area'),
      _booleanField('Limit frame rate', 'limit_framerate'),
    ],
    'game_capture' => [
      _textField('Window', 'window'),
      _textField('Capture mode', 'mode'),
      _booleanField('Capture cursor', 'capture_cursor'),
      _booleanField('Limit frame rate', 'limit_framerate'),
      _booleanField('Capture overlays', 'capture_overlays'),
      _booleanField('Anti-cheat compatibility hook', 'anti_cheat_hook'),
    ],
    'monitor_capture' || 'display_capture' => [
      _numberField('Monitor index', 'monitor', defaultValue: 0),
      _booleanField('Capture cursor', 'capture_cursor'),
    ],
    'scene' => [_textField('Scene', 'scene')],
    'ndi_source' => [
      _textField('NDI source', 'source_name'),
      _booleanField('Sync to main output', 'sync'),
      _booleanField('Use alpha channel', 'use_alpha'),
    ],
    _ => const <DartDataInputSchema>[],
  };
  if (fields.isEmpty) return null;
  return DartDataInputSchema(
    label: 'OBS ${inputKind.trim()} settings',
    kind: DartDataInputKind.object,
    fields: fields,
  );
}

DartDataInputSchema _textField(
  String label,
  String key, {
  bool required = false,
  bool multiline = false,
  bool filePath = false,
}) => DartDataInputSchema(
  label: label,
  key: key,
  kind: filePath
      ? DartDataInputKind.filePath
      : multiline
      ? DartDataInputKind.multilineText
      : DartDataInputKind.text,
  required: required,
  multiline: multiline,
);

DartDataInputSchema _numberField(
  String label,
  String key, {
  dynamic defaultValue,
}) => DartDataInputSchema(
  label: label,
  key: key,
  kind: DartDataInputKind.number,
  defaultValue: defaultValue,
);

DartDataInputSchema _booleanField(String label, String key) =>
    DartDataInputSchema(
      label: label,
      key: key,
      kind: DartDataInputKind.boolean,
    );

DartDataInputSchema _enumerationField(
  String label,
  String key,
  List<String> options,
) => DartDataInputSchema(
  label: label,
  key: key,
  kind: DartDataInputKind.enumeration,
  options: options,
);
