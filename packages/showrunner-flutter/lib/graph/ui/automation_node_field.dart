import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../design_system/controls/controls.dart';
import '../../design_system/tokens/tokens.dart';

/// One-line field editor on a node card. Drafts that do not parse stay local
/// and are marked, matching the inspector's rule for document history.
class AutomationNodeField extends StatefulWidget {
  const AutomationNodeField({
    super.key,
    required this.field,
    required this.value,
    required this.onChanged,
  });
  final ResolvedField field;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  @override
  State<AutomationNodeField> createState() => _AutomationNodeFieldState();
}

class _AutomationNodeFieldState extends State<AutomationNodeField> {
  late final _text = TextEditingController(text: _encode(widget.value));
  final _focus = FocusNode();
  bool _invalid = false;

  static String _encode(Object? value) => switch (value) {
    null => '',
    final String text => text,
    _ => jsonEncode(value),
  };

  @override
  void didUpdateWidget(AutomationNodeField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && old.value != widget.value) {
      _text.text = _encode(widget.value);
      _invalid = false;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String draft) {
    Object? value = draft;
    var invalid = false;
    if (widget.field.kind == GraphFieldKind.number) {
      final number = num.tryParse(draft);
      invalid = number == null || !number.isFinite;
      value = number;
    } else if (widget.field.kind == GraphFieldKind.json) {
      try {
        value = jsonDecode(draft);
      } on FormatException {
        invalid = true;
      }
    }
    if (invalid != _invalid) setState(() => _invalid = invalid);
    if (!invalid) widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        flex: 2,
        child: Text(
          widget.field.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: ShowRunnerColors.textMuted,
            fontSize: 11,
          ),
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        flex: 3,
        child: Align(alignment: Alignment.centerRight, child: _editor()),
      ),
    ],
  );

  Widget _editor() {
    const style = TextStyle(color: Color(0xffe4e8f2), fontSize: 11.5);
    if (widget.field.kind == GraphFieldKind.boolean) {
      return SrCompactSwitch(
        value: widget.value == true,
        label: widget.field.label,
        onChanged: widget.onChanged,
      );
    }
    final options = widget.field.metadata['options'];
    if (widget.field.kind == GraphFieldKind.choice && options is List) {
      final values = {for (final option in options) '$option'};
      return Container(
        height: 26,
        padding: const EdgeInsets.only(left: 8, right: 2),
        decoration: BoxDecoration(
          color: const Color(0xff0f1116),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xff2c3140)),
        ),
        child: SrDropdown<String>(
          isExpanded: true,
          isDense: true,
          iconSize: 16,
          style: style,
          underline: const SizedBox.shrink(),
          value: values.contains('${widget.value}') ? '${widget.value}' : null,
          items: [
            for (final value in values)
              DropdownMenuItem(
                value: value,
                child: Text(value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: widget.onChanged,
        ),
      );
    }
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(
        color: _invalid ? const Color(0xffff7b7b) : const Color(0xff2c3140),
      ),
    );
    return SizedBox(
      height: 26,
      child: TextField(
        controller: _text,
        focusNode: _focus,
        style: style,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          fillColor: const Color(0xff0f1116),
          hintText: 'Not set',
          hintStyle: style.copyWith(color: const Color(0xff5d6579)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 5,
          ),
          enabledBorder: border,
          border: border,
        ),
        onChanged: _changed,
      ),
    );
  }
}
