import 'package:material_ui/material_ui.dart';

import '../../../components/data_inputs/numeric_input_formatter.dart';
import '../channel_points.dart';

final class TwitchChannelPointRewardDialog extends StatefulWidget {
  const TwitchChannelPointRewardDialog({super.key, this.reward});

  final TwitchChannelPointReward? reward;

  @override
  State<TwitchChannelPointRewardDialog> createState() =>
      _TwitchChannelPointRewardDialogState();
}

final class _TwitchChannelPointRewardDialogState
    extends State<TwitchChannelPointRewardDialog> {
  late final TextEditingController _title;
  late final TextEditingController _prompt;
  late final TextEditingController _color;
  late final TextEditingController _cost;
  late final TextEditingController _cooldown;
  late final TextEditingController _maxPerStream;
  late final TextEditingController _maxPerUser;
  late bool _enabled;
  late bool _userInputRequired;
  late bool _skipQueue;

  @override
  void initState() {
    super.initState();
    final reward = widget.reward;
    _title = TextEditingController(text: reward?.title ?? '');
    _prompt = TextEditingController(text: reward?.prompt ?? '');
    _color = TextEditingController(
      text: reward?.backgroundColor.isNotEmpty == true
          ? reward!.backgroundColor
          : '#9147ff',
    );
    _cost = TextEditingController(text: '${reward?.cost ?? 100}');
    _cooldown = TextEditingController(text: reward?.cooldown?.toString() ?? '');
    _maxPerStream = TextEditingController(
      text: reward?.maxRedemptionsPerStream?.toString() ?? '',
    );
    _maxPerUser = TextEditingController(
      text: reward?.maxRedemptionsPerUserPerStream?.toString() ?? '',
    );
    _enabled = reward?.isEnabled ?? true;
    _userInputRequired = reward?.userInputRequired ?? false;
    _skipQueue = reward?.skipQueue ?? false;
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _prompt,
      _color,
      _cost,
      _cooldown,
      _maxPerStream,
      _maxPerUser,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.reward == null
          ? 'Create channel point reward'
          : 'Edit channel point reward',
    ),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Title'),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _prompt,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Prompt'),
            ),
            TextField(
              controller: _color,
              decoration: const InputDecoration(
                labelText: 'Background color',
                hintText: '#9147ff',
              ),
            ),
            TextField(
              controller: _cost,
              inputFormatters: const [
                NumericInputFormatter(decimal: false, signed: false),
              ],
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Cost'),
            ),
            TextField(
              controller: _cooldown,
              inputFormatters: const [
                NumericInputFormatter(decimal: false, signed: false),
              ],
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Global cooldown (seconds)',
              ),
            ),
            TextField(
              controller: _maxPerStream,
              inputFormatters: const [
                NumericInputFormatter(decimal: false, signed: false),
              ],
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Max redemptions per stream',
              ),
            ),
            TextField(
              controller: _maxPerUser,
              inputFormatters: const [
                NumericInputFormatter(decimal: false, signed: false),
              ],
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Max redemptions per viewer per stream',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enabled'),
              value: _enabled,
              onChanged: (value) => setState(() => _enabled = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Require viewer input'),
              value: _userInputRequired,
              onChanged: (value) => setState(() => _userInputRequired = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Skip redemption queue'),
              value: _skipQueue,
              onChanged: (value) => setState(() => _skipQueue = value),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _title.text.trim().isEmpty ? null : _save,
        child: Text(widget.reward == null ? 'Create' : 'Save'),
      ),
    ],
  );

  void _save() {
    Navigator.pop(
      context,
      TwitchChannelPointRewardDraft(
        title: _title.text.trim(),
        prompt: _prompt.text,
        backgroundColor: _color.text.trim(),
        cost: (int.tryParse(_cost.text.trim()) ?? 1).clamp(1, 1000000),
        userInputRequired: _userInputRequired,
        skipQueue: _skipQueue,
        isEnabled: _enabled,
        maxRedemptionsPerStream: _optionalPositiveInt(_maxPerStream.text),
        maxRedemptionsPerUserPerStream: _optionalPositiveInt(_maxPerUser.text),
        cooldown: _optionalPositiveInt(_cooldown.text),
      ),
    );
  }

  int? _optionalPositiveInt(String value) {
    final parsed = int.tryParse(value.trim());
    return parsed == null || parsed < 1 ? null : parsed;
  }
}
