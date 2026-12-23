import 'package:material_ui/material_ui.dart';
import 'package:showrunner_flutter/design_system/tokens/colors.dart';
import 'package:showrunner_flutter/domain/chat/command.dart';
import 'package:showrunner_flutter/domain/chat/message.dart';
import '../../design_system/controls/controls.dart';

class CommandEditorDialog extends StatefulWidget {
  const CommandEditorDialog({super.key, this.command, required this.files});
  final ChatCommand? command;
  final List<String> files;
  @override
  State<CommandEditorDialog> createState() => CommandEditorDialogState();
}

enum _LeftTab { options, cooldowns, sources }

enum _PermissionTab { roles, usersAndGroups }

class CommandEditorDialogState extends State<CommandEditorDialog> {
  final _fields = <String, TextEditingController>{};
  String? _file;
  late CommandMatchMode _mode;
  late CommandArgumentMode _arguments;
  late ChatPermission _permission;
  late CommandGrant _grant;
  late Set<ChatPermission> _roles;
  late Set<ChatOrigin> _origins;
  late bool _ignoreBots,
      _ignoreInternal,
      _bypass,
      _persist,
      _persistUsers,
      _include;
  late Set<ChatPlatform> _platforms;
  late bool _enabled, _caseSensitive;
  _LeftTab _leftTab = _LeftTab.options;
  _PermissionTab _permissionTab = _PermissionTab.roles;
  ChatPermission? _selectedAvailableRole;
  ChatPermission? _selectedAssignedRole;
  Object? _error;

  static const _ruleRoles = [
    ChatPermission.subscriber,
    ChatPermission.vip,
    ChatPermission.moderator,
    ChatPermission.broadcaster,
  ];

  @override
  void initState() {
    super.initState();
    final c = widget.command;
    final values = {
      'Name': c?.name ?? '',
      'Pattern': c?.pattern ?? '!hello',
      'Aliases':
          c?.aliases.join(
            c.matchMode == CommandMatchMode.regex ? '\n' : ', ',
          ) ??
          '',
      'Global cooldown (seconds)':
          '${(c?.globalCooldown.inMilliseconds ?? 0) / 1000}',
      'User cooldown (seconds)':
          '${(c?.userCooldown.inMilliseconds ?? 0) / 1000}',
      'Minimum arguments': '${c?.minimumArguments ?? 0}',
      'Queue ID': c?.queueId ?? 'default',
      'Group': c?.group ?? '',
      'User IDs': c?.users.join(', ') ?? '',
      'Viewer group IDs': c?.groups.join(', ') ?? '',
    };
    for (final entry in values.entries) {
      _fields[entry.key] = TextEditingController(text: entry.value);
    }
    _file =
        c?.automationFile ?? (widget.files.isEmpty ? null : widget.files.first);
    _mode = c?.matchMode ?? CommandMatchMode.command;
    _arguments = c?.argumentMode ?? CommandArgumentMode.quoted;
    _permission = c?.permission ?? ChatPermission.everyone;
    _grant = c?.grant ?? CommandGrant.allow;
    _roles = {...?c?.roles};
    _origins = c == null ? {ChatOrigin.chat} : {...c.origins};
    _ignoreBots = c?.ignoreBots ?? true;
    _ignoreInternal = c?.ignoreInternal ?? true;
    _bypass = c?.broadcasterBypass ?? false;
    _persist = c?.persistCounter ?? true;
    _persistUsers = c?.persistUserCounter ?? true;
    _include = c?.includeInList ?? true;
    _platforms = {...?c?.platforms};
    if (c == null) _platforms.addAll(ChatPlatform.values);
    _enabled = c?.enabled ?? true;
    _caseSensitive = c?.caseSensitive ?? false;
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _save() {
    try {
      String value(String key) => _fields[key]!.text.trim();
      Duration duration(String key) {
        final seconds = double.tryParse(value(key));
        if (seconds == null ||
            !seconds.isFinite ||
            seconds < 0 ||
            seconds > 86400) {
          throw FormatException('$key must be between 0 and 86400.');
        }
        return Duration(milliseconds: (seconds * 1000).round());
      }

      if (_file == null || !widget.files.contains(_file)) {
        throw const FormatException('Select an existing automation.');
      }
      final minimum = int.tryParse(value('Minimum arguments'));
      if (minimum == null || minimum < 0) {
        throw const FormatException(
          'Minimum arguments must be a nonnegative integer.',
        );
      }
      if (value('Queue ID').isEmpty) {
        throw const FormatException('Queue ID is required.');
      }
      final command = ChatCommand(
        id:
            widget.command?.id ??
            'command-${DateTime.now().microsecondsSinceEpoch}',
        name: value('Name'),
        pattern: value('Pattern'),
        automationFile: _file!,
        aliases: value('Aliases')
            .split(_mode == CommandMatchMode.regex ? '\n' : ',')
            .map((a) => a.trim())
            .where((a) => a.isNotEmpty)
            .toList(),
        platforms: _platforms,
        enabled: _enabled,
        caseSensitive: _caseSensitive,
        matchMode: _mode,
        argumentMode: _arguments,
        permission: _permission,
        grant: _grant,
        roles: _roles,
        origins: _origins,
        users: value(
          'User IDs',
        ).split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet(),
        groups: value(
          'Viewer group IDs',
        ).split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet(),
        ignoreBots: _ignoreBots,
        ignoreInternal: _ignoreInternal,
        broadcasterBypass: _bypass,
        persistCounter: _persist,
        persistUserCounter: _persistUsers,
        group: value('Group'),
        includeInList: _include,
        minimumArguments: minimum,
        globalCooldown: duration('Global cooldown (seconds)'),
        userCooldown: duration('User cooldown (seconds)'),
        queueId: value('Queue ID'),
      );
      Navigator.pop(context, command);
    } catch (error) {
      setState(() => _error = error);
    }
  }

  InputDecoration _compactDecoration(String label, {String? hint}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
      );

  Widget _compactField(
    String key, {
    String? label,
    String? hint,
    int maxLines = 1,
  }) => TextField(
    controller: _fields[key],
    maxLines: maxLines,
    style: const TextStyle(fontSize: 13),
    decoration: _compactDecoration(label ?? key, hint: hint),
  );

  Widget _compactSelect<T>(
    String label,
    T value,
    List<T> values,
    ValueChanged<T> onChanged, {
    String Function(T)? format,
  }) => SrDropdownField<T>(
    initialValue: value,
    isDense: true,
    isExpanded: true,
    style: const TextStyle(fontSize: 13, color: ShowRunnerColors.text),
    decoration: _compactDecoration(label),
    items: values
        .map(
          (v) => DropdownMenuItem(
            value: v,
            child: Text(
              format != null ? format(v) : v.toString().split('.').last,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        )
        .toList(),
    onChanged: (next) {
      if (next != null) setState(() => onChanged(next));
    },
  );

  Widget _inlineToggle(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) => InkWell(
    borderRadius: BorderRadius.circular(4),
    onTap: () => setState(() => onChanged(!value)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.scale(
            scale: 0.78,
            child: Switch(
              value: value,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (v) => setState(() => onChanged(v)),
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: ShowRunnerColors.text,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _tabButton(String label, bool active, VoidCallback onTap) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(4),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: active ? ShowRunnerColors.primary : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: active ? FontWeight.w600 : FontWeight.w500,
          color: active
              ? ShowRunnerColors.text
              : ShowRunnerColors.textSecondary,
        ),
      ),
    ),
  );

  Widget _buildLeftTabContent() {
    switch (_leftTab) {
      case _LeftTab.options:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _inlineToggle(
              'Ignore bot accounts',
              _ignoreBots,
              (v) => _ignoreBots = v,
            ),
            _inlineToggle(
              'Ignore internal messages',
              _ignoreInternal,
              (v) => _ignoreInternal = v,
            ),
            _inlineToggle(
              'Persist total counters',
              _persist,
              (v) => _persist = v,
            ),
            _inlineToggle(
              'Persist user counters',
              _persistUsers,
              (v) => _persistUsers = v,
            ),
            _inlineToggle(
              'Case sensitive',
              _caseSensitive,
              (v) => _caseSensitive = v,
            ),
            _inlineToggle(
              'Broadcaster bypasses rules',
              _bypass,
              (v) => _bypass = v,
            ),
          ],
        );
      case _LeftTab.cooldowns:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _compactField(
                    'Global cooldown (seconds)',
                    label: 'Global cooldown (s)',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _compactField(
                    'User cooldown (seconds)',
                    label: 'User cooldown (s)',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _compactField('Minimum arguments')),
                const SizedBox(width: 10),
                Expanded(
                  child: _compactSelect(
                    'Argument parsing',
                    _arguments,
                    CommandArgumentMode.values,
                    (v) => _arguments = v,
                  ),
                ),
              ],
            ),
          ],
        );
      case _LeftTab.sources:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            const Text(
              'Platforms',
              style: TextStyle(
                fontSize: 12,
                color: ShowRunnerColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final platform in ChatPlatform.values)
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      platform.name,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _platforms.contains(platform),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _platforms.add(platform);
                      } else {
                        _platforms.remove(platform);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Message sources',
              style: TextStyle(
                fontSize: 12,
                color: ShowRunnerColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final origin in ChatOrigin.values)
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      origin.name,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _origins.contains(origin),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _origins.add(origin);
                      } else {
                        _origins.remove(origin);
                      }
                    }),
                  ),
              ],
            ),
          ],
        );
    }
  }

  Widget _roleListPane({
    required String title,
    required List<ChatPermission> roles,
    required ChatPermission? selected,
    required ValueChanged<ChatPermission> onSelect,
    required ValueChanged<ChatPermission> onDoubleTap,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: ShowRunnerColors.textSecondary,
          ),
        ),
      ),
      Expanded(
        child: Container(
          decoration: BoxDecoration(
            color: ShowRunnerColors.surfaceCard,
            border: Border.all(color: ShowRunnerColors.surfaceBorder),
            borderRadius: BorderRadius.circular(6),
          ),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            children: [
              for (final role in roles)
                Listener(
                  key: Key('role_${title}_${role.name}'),
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => onSelect(role),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: () => onDoubleTap(role),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      color: selected == role
                          ? ShowRunnerColors.highlight
                          : Colors.transparent,
                      child: Text(
                        role.name,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: selected == role
                              ? ShowRunnerColors.text
                              : ShowRunnerColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );

  void _assignRole(ChatPermission role) {
    setState(() {
      _roles.add(role);
      _selectedAvailableRole = null;
      _selectedAssignedRole = role;
    });
  }

  void _unassignRole(ChatPermission role) {
    setState(() {
      _roles.remove(role);
      _selectedAssignedRole = null;
      _selectedAvailableRole = role;
    });
  }

  Widget _buildPermissionsPane() {
    final availableRoles = _ruleRoles
        .where((r) => !_roles.contains(r))
        .toList();
    final assignedRoles = _ruleRoles.where(_roles.contains).toList();
    final assignedTitle = _grant == CommandGrant.allow ? 'Allowed' : 'Denied';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Permissions',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: ShowRunnerColors.text,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _compactSelect(
                'Minimum role',
                _permission,
                ChatPermission.values,
                (v) => _permission = v,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _compactSelect(
                'Grant type',
                _grant,
                CommandGrant.values,
                (v) => _grant = v,
                format: (g) => g == CommandGrant.allow ? 'Allow' : 'Deny',
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          children: [
            _tabButton(
              'Role Rules',
              _permissionTab == _PermissionTab.roles,
              () => setState(() => _permissionTab = _PermissionTab.roles),
            ),
            _tabButton(
              'Users & Groups',
              _permissionTab == _PermissionTab.usersAndGroups,
              () => setState(
                () => _permissionTab = _PermissionTab.usersAndGroups,
              ),
            ),
          ],
        ),
        const Divider(height: 1, color: ShowRunnerColors.surfaceBorder),
        const SizedBox(height: 8),
        if (_permissionTab == _PermissionTab.roles) ...[
          SizedBox(
            height: 204,
            child: Row(
              children: [
                Expanded(
                  child: _roleListPane(
                    title: 'Available',
                    roles: availableRoles,
                    selected: _selectedAvailableRole,
                    onSelect: (r) => setState(() => _selectedAvailableRole = r),
                    onDoubleTap: _assignRole,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 34,
                        height: 28,
                        child: OutlinedButton(
                          key: const Key('assignRoleButton'),
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: _selectedAvailableRole == null
                              ? null
                              : () => _assignRole(_selectedAvailableRole!),
                          child: const Text(
                            '>>',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: 34,
                        height: 28,
                        child: OutlinedButton(
                          key: const Key('unassignRoleButton'),
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: _selectedAssignedRole == null
                              ? null
                              : () => _unassignRole(_selectedAssignedRole!),
                          child: const Text(
                            '<<',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _roleListPane(
                    title: assignedTitle,
                    roles: assignedRoles,
                    selected: _selectedAssignedRole,
                    onSelect: (r) => setState(() => _selectedAssignedRole = r),
                    onDoubleTap: _unassignRole,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Empty Allow permits everyone matching Minimum role; empty Deny blocks everyone. Double-click a role to move it.',
            style: TextStyle(
              fontSize: 11.5,
              color: ShowRunnerColors.textSecondary,
            ),
          ),
        ] else ...[
          const SizedBox(height: 4),
          _compactField(
            'User IDs',
            label: 'User IDs (platform:userId, comma separated)',
            maxLines: 3,
          ),
          const SizedBox(height: 10),
          _compactField(
            'Viewer group IDs',
            label: 'Viewer group IDs (comma separated)',
            maxLines: 3,
          ),
          const SizedBox(height: 8),
          const Text(
            'Users and viewer groups act as alternatives inside the active Grant type.',
            style: TextStyle(
              fontSize: 11.5,
              color: ShowRunnerColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLeftPane() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: _compactField('Name')),
          const SizedBox(width: 8),
          _inlineToggle('Enabled', _enabled, (v) => _enabled = v),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _compactSelect(
              'Match mode',
              _mode,
              CommandMatchMode.values,
              (v) => _mode = v,
            ),
          ),
          const SizedBox(width: 8),
          _inlineToggle('Include', _include, (v) => _include = v),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _compactField('Pattern'),
                const SizedBox(height: 8),
                _compactField(
                  'Aliases',
                  label: _mode == CommandMatchMode.regex
                      ? 'Aliases (one regex per line)'
                      : 'Aliases (comma separated)',
                  maxLines: _mode == CommandMatchMode.regex ? 2 : 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SrDropdownField<String>(
                  initialValue: widget.files.contains(_file) ? _file : null,
                  isDense: true,
                  isExpanded: true,
                  style: const TextStyle(
                    fontSize: 13,
                    color: ShowRunnerColors.text,
                  ),
                  decoration: _compactDecoration(
                    'Automation',
                    hint: widget.files.isEmpty
                        ? 'Create an automation first'
                        : null,
                  ),
                  items: widget.files
                      .map(
                        (file) => DropdownMenuItem(
                          value: file,
                          child: Text(file, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _file = v),
                ),
                const SizedBox(height: 8),
                _compactField('Queue ID'),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _compactField('Group'),
      const SizedBox(height: 10),
      Wrap(
        spacing: 4,
        children: [
          _tabButton(
            'Options',
            _leftTab == _LeftTab.options,
            () => setState(() => _leftTab = _LeftTab.options),
          ),
          _tabButton(
            'Cooldowns',
            _leftTab == _LeftTab.cooldowns,
            () => setState(() => _leftTab = _LeftTab.cooldowns),
          ),
          _tabButton(
            'Sources',
            _leftTab == _LeftTab.sources,
            () => setState(() => _leftTab = _LeftTab.sources),
          ),
        ],
      ),
      const Divider(height: 1, color: ShowRunnerColors.surfaceBorder),
      const SizedBox(height: 6),
      SizedBox(
        height: 176,
        child: SingleChildScrollView(child: _buildLeftTabContent()),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.command == null
                          ? 'New chat command'
                          : 'Edit chat command',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Divider(height: 1, color: ShowRunnerColors.surfaceBorder),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 11, child: _buildLeftPane()),
                        const VerticalDivider(
                          width: 24,
                          thickness: 1,
                          color: ShowRunnerColors.surfaceBorder,
                        ),
                        Expanded(flex: 9, child: _buildPermissionsPane()),
                      ],
                    ),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  '$_error',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Divider(height: 1, color: ShowRunnerColors.surfaceBorder),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _save,
                    child: const Text('Save command'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
