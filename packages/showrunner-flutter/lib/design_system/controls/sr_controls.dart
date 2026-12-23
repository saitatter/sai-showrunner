import 'package:material_ui/material_ui.dart';

import '../tokens/tokens.dart';

class SrPanel extends StatelessWidget {
  const SrPanel({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding ?? const EdgeInsets.all(ShowRunnerSpacing.content),
    decoration: BoxDecoration(
      color: ShowRunnerColors.surfaceCard,
      border: Border.all(color: ShowRunnerColors.surfaceBorder),
      borderRadius: BorderRadius.circular(ShowRunnerSpacing.radius),
    ),
    child: child,
  );
}

class SrButton extends StatelessWidget {
  const SrButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.tooltip,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        fixedSize: const Size.fromHeight(ShowRunnerSpacing.controlHeight),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ShowRunnerSpacing.radius),
        ),
      ),
      child: child,
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class SrIconButton extends StatelessWidget {
  const SrIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.visualDensity,
    this.iconSize,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final VisualDensity? visualDensity;
  final double? iconSize;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: icon,
    visualDensity: visualDensity,
    iconSize: iconSize,
  );
}

class SrTextField extends StatelessWidget {
  const SrTextField({
    super.key,
    this.controller,
    this.labelText,
    this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.maxLines = 1,
    this.autofocus = false,
  });

  final TextEditingController? controller;
  final String? labelText;
  final String? hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int maxLines;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    maxLines: maxLines,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(labelText: labelText, hintText: hintText),
  );
}

/// Dense on/off control for list rows where a full-size [Switch] is too tall.
class SrCompactSwitch extends StatelessWidget {
  const SrCompactSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Announced to assistive technology and shown as a tooltip.
  final String label;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    void toggle() => onChanged?.call(!value);
    return Semantics(
      container: true,
      toggled: value,
      enabled: onChanged != null,
      label: label,
      onTap: onChanged == null ? null : toggle,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: _SwitchTrack(
          value: value,
          onToggle: onChanged == null ? null : toggle,
        ),
      ),
    );
  }
}

class _SwitchTrack extends StatefulWidget {
  const _SwitchTrack({required this.value, required this.onToggle});

  final bool value;
  final VoidCallback? onToggle;

  @override
  State<_SwitchTrack> createState() => _SwitchTrackState();
}

class _SwitchTrackState extends State<_SwitchTrack> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.value;
    return FocusableActionDetector(
      enabled: widget.onToggle != null,
      mouseCursor: widget.onToggle == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onShowHoverHighlight: (value) => setState(() => _hovered = value),
      onShowFocusHighlight: (value) => setState(() => _focused = value),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onToggle?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            width: 30,
            height: 17,
            padding: const EdgeInsets.all(2),
            alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: on
                  ? (_hovered
                        ? ShowRunnerColors.accentHover
                        : ShowRunnerColors.accent)
                  : ShowRunnerColors.controlTrack,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: _focused
                    ? Colors.white
                    : on
                    ? Colors.transparent
                    : _hovered
                    ? ShowRunnerColors.textMuted
                    : ShowRunnerColors.controlTrackBorder,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? Colors.white : const Color(0xffb4bbcc),
              ),
              child: const SizedBox.square(dimension: 11),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin draggable divider used between resizable desktop panels.
class SrSplitter extends StatelessWidget {
  const SrSplitter({
    super.key,
    required this.axis,
    required this.onDelta,
    this.onDragEnd,
  });

  /// [Axis.vertical] renders a vertical divider and tracks horizontal drags.
  final Axis axis;
  final ValueChanged<double> onDelta;
  final VoidCallback? onDragEnd;

  @override
  Widget build(BuildContext context) {
    final vertical = axis == Axis.vertical;
    return Semantics(
      label: vertical ? 'Resize sidebar' : 'Resize panel',
      container: true,
      child: MouseRegion(
        cursor: vertical
            ? SystemMouseCursors.resizeColumn
            : SystemMouseCursors.resizeRow,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: vertical
              ? (details) => onDelta(details.primaryDelta ?? 0)
              : null,
          onVerticalDragUpdate: vertical
              ? null
              : (details) => onDelta(details.primaryDelta ?? 0),
          onHorizontalDragEnd: vertical ? (_) => onDragEnd?.call() : null,
          onVerticalDragEnd: vertical ? null : (_) => onDragEnd?.call(),
          child: SizedBox(
            width: vertical ? 8 : double.infinity,
            height: vertical ? double.infinity : 8,
            child: Center(
              child: Container(
                width: vertical ? 1 : double.infinity,
                height: vertical ? double.infinity : 1,
                color: ShowRunnerColors.surfaceBorder,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
