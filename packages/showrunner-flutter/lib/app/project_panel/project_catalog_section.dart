part of '../project_panel.dart';

class ProjectCatalogSection extends StatelessWidget {
  const ProjectCatalogSection({
    super.key,
    required this.future,
    required this.compact,
    required this.emptyLabel,
    required this.builder,
  });

  final Future<ShowRunnerProjectCatalog> future;
  final bool compact;
  final String emptyLabel;
  final List<Widget> Function(ShowRunnerProjectCatalog catalog) builder;

  @override
  Widget build(BuildContext context) => FutureBuilder<ShowRunnerProjectCatalog>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return Padding(
          padding: EdgeInsets.only(left: 54, top: 4, bottom: 4),
          child: const Align(
            alignment: Alignment.centerLeft,
            child: SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
          ),
        );
      }
      if (snapshot.hasError) {
        return Padding(
          padding: EdgeInsets.fromLTRB(54, 4, 8, 4),
          child: Text(
            'Unable to load project items',
            style: TextStyle(
              color: ShowRunnerColors.textMuted,
              fontSize: compact ? 11.5 : 12.5,
            ),
          ),
        );
      }
      final catalog = snapshot.data;
      if (catalog == null) return const SizedBox.shrink();
      final items = builder(catalog);
      return items.isEmpty
          ? Padding(
              padding: EdgeInsets.fromLTRB(54, 3, 8, 5),
              child: Text(
                emptyLabel,
                style: TextStyle(
                  color: ShowRunnerColors.textMuted,
                  fontSize: compact ? 11.5 : 12.5,
                ),
              ),
            )
          : Column(children: items);
    },
  );
}

class _ResourceCatalogEntries extends StatelessWidget {
  const _ResourceCatalogEntries({
    required this.future,
    required this.resourceType,
    required this.compact,
    required this.emptyLabel,
    required this.builder,
    this.filter,
  });

  final Future<ShowRunnerProjectCatalog> future;
  final String resourceType;
  final bool compact;
  final String emptyLabel;
  final List<Widget> Function(List<ProjectResourceCatalogEntry> entries)
  builder;
  final bool Function(ProjectResourceCatalogEntry entry)? filter;

  @override
  Widget build(BuildContext context) => ProjectCatalogSection(
    future: future,
    compact: compact,
    emptyLabel: emptyLabel,
    builder: (catalog) {
      final entries = (catalog.resources[resourceType] ?? const [])
          .where(filter ?? (_) => true)
          .toList(growable: false);
      return builder(entries);
    },
  );
}

/// Caption separating the navigation areas of the sidebar.
class _ProjectSectionLabel extends StatelessWidget {
  const _ProjectSectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 12, 5),
    child: Text(
      title,
      style: const TextStyle(
        color: ShowRunnerColors.textMuted,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Shared row surface: inset rounded highlight, leading icon and aligned text.
class _SidebarRow extends StatelessWidget {
  const _SidebarRow({
    required this.leading,
    required this.title,
    required this.compact,
    required this.onTap,
    this.selected = false,
    this.indent = 0,
    this.onSecondaryTap,
    this.trailing = const [],
  });

  final Widget leading;
  final Widget title;
  final bool compact;
  final bool selected;
  final double indent;
  final VoidCallback onTap;
  final VoidCallback? onSecondaryTap;
  final List<Widget> trailing;

  static double fontSize({required bool compact}) => compact ? 13 : 14;

  static TextStyle textStyle({required bool compact, bool selected = false}) =>
      TextStyle(
        color: selected ? Colors.white : const Color(0xffd3d8e4),
        fontSize: fontSize(compact: compact),
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
    child: Material(
      color: selected ? ShowRunnerColors.accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        onSecondaryTap: onSecondaryTap,
        hoverColor: ShowRunnerColors.rowHover,
        child: SizedBox(
          height: compact ? 26 : 32,
          child: Row(
            children: [
              Container(
                width: 3,
                height: compact ? 14 : 18,
                decoration: BoxDecoration(
                  color: selected
                      ? ShowRunnerColors.accentHover
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              SizedBox(width: 9 + indent),
              SizedBox(width: 18, child: Center(child: leading)),
              const SizedBox(width: 10),
              Expanded(child: title),
              ...trailing,
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ProjectGroupBlock extends StatelessWidget {
  const _ProjectGroupBlock({
    required this.id,
    required this.title,
    required this.icon,
    required this.expanded,
    required this.compact,
    required this.onToggle,
    required this.children,
    this.onCreate,
  });

  final String id;
  final String title;
  final IconData icon;
  final bool expanded;
  final bool compact;
  final ValueChanged<String> onToggle;
  final List<Widget> children;
  final FutureOr<void> Function()? onCreate;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SidebarRow(
        leading: Icon(icon, size: 17, color: ShowRunnerColors.textMuted),
        title: Text(
          title,
          overflow: TextOverflow.ellipsis,
          style: _SidebarRow.textStyle(compact: compact),
        ),
        compact: compact,
        onTap: () => onToggle(id),
        trailing: [
          if (onCreate != null)
            IconButton(
              tooltip: 'Create $title',
              onPressed: () => onCreate!.call(),
              icon: const Icon(Icons.add, size: 16),
              color: ShowRunnerColors.textMuted,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 24, height: 24),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          const SizedBox(width: 2),
          _SidebarChevron(expanded: expanded),
        ],
      ),
      if (expanded) ...children,
    ],
  );
}

class _SidebarChevron extends StatelessWidget {
  const _SidebarChevron({required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) => Icon(
    expanded ? Icons.keyboard_arrow_down : Icons.chevron_right,
    size: 17,
    color: ShowRunnerColors.textMuted,
  );
}

class _ProjectItemRow extends StatelessWidget {
  const _ProjectItemRow({
    required this.title,
    required this.icon,
    required this.selected,
    required this.compact,
    required this.onTap,
    this.indent = 0,
    this.onRename,
    this.onDelete,
  });

  final String title;
  final IconData icon;
  final bool selected;
  final bool compact;
  final int indent;
  final VoidCallback onTap;
  final FutureOr<void> Function(String name)? onRename;
  final FutureOr<void> Function()? onDelete;

  @override
  Widget build(BuildContext context) => _SidebarRow(
    leading: Icon(
      icon,
      size: indent == 0 ? 17 : 15,
      color: selected
          ? ShowRunnerColors.accentText
          : ShowRunnerColors.textMuted,
    ),
    title: Text(
      title,
      overflow: TextOverflow.ellipsis,
      style: _SidebarRow.textStyle(compact: compact, selected: selected),
    ),
    compact: compact,
    selected: selected,
    indent: indent * 16,
    onTap: onTap,
    onSecondaryTap: onRename == null && onDelete == null
        ? null
        : () => unawaited(_showContextMenu(context)),
  );

  Future<void> _showContextMenu(BuildContext context) async {
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onRename != null)
              ListTile(
                leading: const Icon(Icons.drive_file_rename_outline),
                title: const Text('Rename'),
                onTap: () => Navigator.pop(context, 'rename'),
              ),
            if (onDelete != null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (action == 'rename' && onRename != null) {
      final name = await showDialog<String>(
        context: context,
        builder: (context) => _RenameProjectItemDialog(initialName: title),
      );
      if (name != null && name.trim().isNotEmpty) {
        await onRename!(name.trim());
      }
    } else if (action == 'delete' && onDelete != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete $title?'),
          content: const Text('This action cannot be undone.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (confirmed == true) await onDelete!();
    }
  }
}

class _RenameProjectItemDialog extends StatefulWidget {
  const _RenameProjectItemDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameProjectItemDialog> createState() =>
      _RenameProjectItemDialogState();
}

class _RenameProjectItemDialogState extends State<_RenameProjectItemDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Rename ${widget.initialName}'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      onSubmitted: (value) => Navigator.pop(context, value),
      decoration: const InputDecoration(labelText: 'Name'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('Rename'),
      ),
    ],
  );
}
