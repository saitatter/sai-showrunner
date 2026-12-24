import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../tokens/tokens.dart';

/// Drop-down with a compact menu under the control. The stock Material button
/// fixes 48 px rows and 8 px of blank space around its menu.
class SrDropdown<T> extends StatefulWidget {
  const SrDropdown({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.hint,
    this.isExpanded = false,
    this.isDense = false,
    this.iconSize = 24,
    this.style,
    this.underline,
  }) : decoration = null;

  const SrDropdown._decorated({
    required this.items,
    required this.value,
    required this.onChanged,
    required InputDecoration this.decoration,
    required this.isExpanded,
    required this.isDense,
    this.hint,
    this.style,
  }) : iconSize = 24,
       underline = null;

  final List<DropdownMenuItem<T>> items;
  final T? value;
  final ValueChanged<T?>? onChanged;
  final Widget? hint;
  final bool isExpanded;
  final bool isDense;
  final double iconSize;
  final TextStyle? style;
  final Widget? underline;
  final InputDecoration? decoration;

  @override
  State<SrDropdown<T>> createState() => _SrDropdownState<T>();
}

class _SrDropdownState<T> extends State<SrDropdown<T>> {
  static const _rowHeight = 32.0, _maxHeight = 360.0, _gap = 2.0;
  bool _open = false, _focused = false, _hovered = false;

  bool get _enabled => widget.items.isNotEmpty && widget.onChanged != null;

  int? get _selected {
    final index = widget.items.indexWhere((item) => item.value == widget.value);
    return index < 0 ? null : index;
  }

  Future<void> _show() async {
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    // Transforming the whole rectangle keeps the menu aligned on zoomed canvases.
    final button = MatrixUtils.transformRect(
      box.getTransformTo(overlay),
      Offset.zero & box.size,
    );
    final height = math.min(_maxHeight, widget.items.length * _rowHeight + 2);
    final below = overlay.size.height - button.bottom;
    final top = below < height + 8 && button.top > below
        ? math.max(8.0, button.top - _gap - height)
        : button.bottom + _gap;
    final selected = _selected;
    setState(() => _open = true);
    final picked = await showMenu<DropdownMenuItem<T>>(
      context: context,
      position: RelativeRect.fromLTRB(
        button.left,
        top,
        overlay.size.width - button.right,
        0,
      ),
      constraints: BoxConstraints(
        minWidth: button.width,
        maxWidth: math.max(button.width, 420),
        maxHeight: _maxHeight,
      ),
      items: [
        for (final (index, item) in widget.items.indexed)
          PopupMenuItem(
            value: item,
            enabled: item.enabled,
            height: _rowHeight,
            padding: EdgeInsets.zero,
            child: _MenuRow(selected: index == selected, child: item.child),
          ),
      ],
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (picked != null) widget.onChanged?.call(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.titleMedium!.merge(widget.style);
    final style = _enabled ? base : base.copyWith(color: theme.disabledColor);
    final selected = _selected;
    final hint = widget.hint;
    final entries = [
      ...widget.items,
      if (hint != null)
        DefaultTextStyle(
          style: base.copyWith(color: theme.hintColor),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            child: hint,
          ),
        ),
    ];
    // Every entry is laid out, so the control is as wide as its widest one.
    final Widget current = entries.isEmpty
        ? const SizedBox.shrink()
        : IndexedStack(
            index: selected ?? (hint == null ? null : widget.items.length),
            alignment: AlignmentDirectional.centerStart,
            children: [
              for (final entry in entries)
                widget.isDense ? entry : SizedBox(height: 48, child: entry),
            ],
          );
    final arrow = Icon(
      Icons.arrow_drop_down,
      size: widget.iconSize,
      color: _enabled ? Colors.white70 : Colors.white10,
    );
    final decoration = widget.decoration;
    final lineHeight = MediaQuery.textScalerOf(
      context,
    ).scale((base.fontSize ?? 14) * (base.height ?? 1));
    Widget result = DefaultTextStyle(
      style: style,
      // A field is as wide as its panel, so long entries are shortened.
      maxLines: decoration == null ? null : 1,
      overflow: decoration == null ? TextOverflow.clip : TextOverflow.ellipsis,
      child: SizedBox(
        height: widget.isDense
            ? math.max(lineHeight, math.max(widget.iconSize, 24))
            : null,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.isExpanded)
              Expanded(child: current)
            else if (decoration != null)
              Flexible(child: current)
            else
              current,
            if (decoration == null) arrow,
          ],
        ),
      ),
    );
    if (decoration != null) {
      result = InputDecorator(
        decoration: decoration.copyWith(
          enabled: _enabled && decoration.enabled,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 36,
            minHeight: 24,
          ),
          suffixIcon: Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: arrow,
          ),
        ),
        isEmpty: selected == null && hint == null,
        isFocused: _focused || _open,
        isHovering: _hovered,
        child: result,
      );
    } else {
      result = Stack(
        children: [
          result,
          Positioned(
            left: 0,
            right: 0,
            bottom: widget.isDense ? 0 : 8,
            child:
                widget.underline ??
                const SizedBox(
                  height: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: Color(0xffbdbdbd), width: 0),
                      ),
                    ),
                  ),
                ),
          ),
        ],
      );
    }
    return Semantics(
      button: true,
      enabled: _enabled,
      expanded: _open,
      child: InkWell(
        onTap: _enabled ? _show : null,
        onFocusChange: (value) => setState(() => _focused = value),
        onHover: (value) => setState(() => _hovered = value),
        borderRadius: BorderRadius.circular(4),
        hoverColor: Colors.transparent,
        focusColor: decoration == null ? null : Colors.transparent,
        child: result,
      ),
    );
  }
}

/// [SrDropdown] as a form control that keeps its own selection, like the other
/// input fields; a new [initialValue] replaces it.
class SrDropdownField<T> extends StatefulWidget {
  const SrDropdownField({
    super.key,
    required this.items,
    required this.initialValue,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    this.hint,
    this.isExpanded = false,
    this.isDense = true,
    this.style,
  });
  final List<DropdownMenuItem<T>> items;
  final T? initialValue;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final Widget? hint;
  final bool isExpanded;
  final bool isDense;
  final TextStyle? style;

  @override
  State<SrDropdownField<T>> createState() => _SrDropdownFieldState<T>();
}

class _SrDropdownFieldState<T> extends State<SrDropdownField<T>> {
  late T? _value = widget.initialValue;

  @override
  void didUpdateWidget(SrDropdownField<T> old) {
    super.didUpdateWidget(old);
    if (old.initialValue != widget.initialValue) _value = widget.initialValue;
  }

  @override
  Widget build(BuildContext context) => SrDropdown<T>._decorated(
    items: widget.items,
    value: _value,
    onChanged: widget.onChanged == null
        ? null
        : (value) {
            setState(() => _value = value);
            widget.onChanged!(value);
          },
    decoration: widget.decoration,
    hint: widget.hint,
    isExpanded: widget.isExpanded,
    isDense: widget.isDense,
    style: widget.style,
  );
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({required this.selected, required this.child});
  final bool selected;
  final Widget child;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  @override
  void initState() {
    super.initState();
    if (!widget.selected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: .5);
    });
  }

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 32),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    alignment: AlignmentDirectional.centerStart,
    color: widget.selected ? ShowRunnerColors.accentSoft : null,
    child: widget.child,
  );
}
