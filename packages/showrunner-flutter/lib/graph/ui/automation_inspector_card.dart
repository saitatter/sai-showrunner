import 'package:material_ui/material_ui.dart';
import '../../design_system/tokens/tokens.dart';

/// Collapsible inspector section.
class AutomationInspectorCard extends StatefulWidget {
  const AutomationInspectorCard({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.iconColor = ShowRunnerColors.accentText,
    this.trailing,
  });
  final String title;
  final IconData icon;
  final Color iconColor;
  final String? trailing;
  final List<Widget> children;

  @override
  State<AutomationInspectorCard> createState() =>
      _AutomationInspectorCardState();
}

class _AutomationInspectorCardState extends State<AutomationInspectorCard> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Material(
      color: const Color(0xff181b22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: Color(0xff2c3140)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: const Color(0xff20242f),
            child: Semantics(
              button: true,
              expanded: _expanded,
              child: InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      Icon(widget.icon, size: 16, color: widget.iconColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.title,
                          style: const TextStyle(
                            color: Color(0xffe4e8f2),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (widget.trailing case final trailing?)
                        Text(
                          trailing,
                          style: const TextStyle(
                            color: ShowRunnerColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      const SizedBox(width: 6),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 17,
                        color: ShowRunnerColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: widget.children,
              ),
            ),
        ],
      ),
    ),
  );
}

/// Label above value, for facts that cannot be edited.
class AutomationInspectorFact extends StatelessWidget {
  const AutomationInspectorFact(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: ShowRunnerColors.textMuted,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 2),
        SelectableText(value, style: const TextStyle(fontSize: 13)),
      ],
    ),
  );
}

class AutomationInspectorButton extends StatelessWidget {
  const AutomationInspectorButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(
        fontFamily: ShowRunnerTypography.uiFontFamily,
        fontSize: 13,
      ),
    ),
    icon: icon == null ? null : Icon(icon, size: 16),
    label: Text(label),
  );
}
