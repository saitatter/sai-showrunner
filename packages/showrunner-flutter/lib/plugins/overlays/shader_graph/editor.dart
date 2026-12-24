import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../../design_system/controls/controls.dart';
import '../../../graph/editor/graph_node_menu.dart';
import '../../../graph/editor/graph_toolbar.dart';
import '../../../graph/editor/graph_workspace.dart';
import 'compiler.dart';
import 'controller.dart';
import 'inspector.dart';
import 'model.dart';
import 'shader_compile_panel.dart';
import 'shader_graph_adapter.dart';

final class ShaderGraphEditorResult {
  const ShaderGraphEditorResult({
    required this.graph,
    required this.glsl,
    required this.uniforms,
    required this.bindings,
  });
  final ShaderDocument graph;
  final String glsl;
  final Map<String, dynamic> uniforms, bindings;
}

/// Shaders in the shared graph editor, with starters and compilation.
class ShaderGraphEditorDialog extends StatefulWidget {
  const ShaderGraphEditorDialog({super.key, required this.config});
  final Map<String, dynamic> config;
  @override
  State<ShaderGraphEditorDialog> createState() =>
      _ShaderGraphEditorDialogState();
}

class _ShaderGraphEditorDialogState extends State<ShaderGraphEditorDialog> {
  final _workspace = GlobalKey<GraphWorkspaceState>();
  final _invalidFields = <(String, String)>{};
  late final ShaderEditorController editor;
  late final ShaderDocument _initial;
  bool _unreadable = false;
  bool _showPalette = true, _showGlsl = false;
  String? _starter;

  /// The last compilation, and the document it can apply; a node preview has
  /// none. Both are dropped as soon as the shader changes.
  ShaderGraphCompileResult? _result;
  ShaderDocument? _compiled;
  int _resultRevision = -1;

  /// Replaced with the document, so dialogs and drafts of the old one expire.
  Object _session = Object();

  @override
  void initState() {
    super.initState();
    ShaderDocument initial;
    try {
      final raw = widget.config['shaderGraph'];
      initial = raw == null
          ? createDefaultShaderDocument()
          : ShaderDocument.fromJson(raw as Map);
    } catch (_) {
      _unreadable = true;
      initial = createShaderDocument();
    }
    _initial = initial;
    editor = ShaderEditorController(initial);
    editor.graph.addListener(_changed);
    _fitAfterLayout();
  }

  @override
  void dispose() {
    editor.graph.removeListener(_changed);
    editor.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_resultRevision != editor.graph.semanticRevision) _clearResult();
      _invalidFields.removeWhere(
        (key) => !editor.document.space.nodes.containsKey(key.$1),
      );
    });
  }

  void _clearResult() {
    _result = null;
    _compiled = null;
  }

  void _fitAfterLayout() => WidgetsBinding.instance.addPostFrameCallback(
    (_) => _workspace.currentState?.fitGraph(),
  );

  void _load(ShaderDocument document, {String? starter}) {
    _starter = starter;
    _session = Object();
    _invalidFields.clear();
    _clearResult();
    editor.load(document);
    _fitAfterLayout();
  }

  void _compile() => setState(() {
    _compiled = editor.document;
    _result = editor.compile();
    _resultRevision = editor.graph.semanticRevision;
  });

  void _previewNode() {
    final selected = editor.graph.selection.nodes.singleOrNull;
    final preview = selected == null
        ? null
        : createShaderNodePreviewGraph(editor.document, selected);
    if (preview == null) return;
    setState(() {
      _compiled = null;
      _result = compileShaderGraph(preview);
      _resultRevision = editor.graph.semanticRevision;
    });
  }

  void _apply() {
    final document = _compiled!;
    Navigator.pop(
      context,
      ShaderGraphEditorResult(
        graph: document,
        glsl: _result!.glsl,
        uniforms: collectShaderUniformDefaults(document),
        bindings: collectShaderUniformBindings(document),
      ),
    );
  }

  String get _status => _invalidFields.isNotEmpty
      ? 'Invalid value'
      : _compiled == null
      ? 'Not compiled'
      : _result!.isValid
      ? 'Compiled'
      : 'Does not compile';

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: 1500,
      height: 950,
      child: _unreadable ? const _UnreadableShader() : _buildWorkspace(),
    ),
  );

  Widget _buildWorkspace() {
    final adapter = ShaderGraphAdapter(editor, session: _session);
    final graph = editor.graph;
    return GraphWorkspace(
      key: _workspace,
      adapter: adapter,
      title: 'Shader Graph',
      status: _status,
      toolbarStart: [
        GraphToolGroup([
          Container(
            width: 170,
            padding: const EdgeInsets.only(left: 10, right: 4),
            child: SrDropdown<String>(
              value: _starter,
              isDense: true,
              isExpanded: true,
              iconSize: 18,
              underline: const SizedBox.shrink(),
              style: graphToolbarTextStyle,
              hint: const Text(
                'Starter graph',
                style: graphToolbarTextStyle,
                overflow: TextOverflow.ellipsis,
              ),
              items: [
                for (final item in shaderGraphStarters)
                  DropdownMenuItem(
                    value: item.id,
                    child: Text(item.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (id) {
                if (id != null) {
                  _load(createShaderGraphStarter(id), starter: id);
                }
              },
            ),
          ),
          GraphToolButton(
            tooltip: 'Reset graph',
            icon: Icons.restart_alt,
            onPressed: () => _load(_initial),
          ),
        ]),
      ],
      toolbarTools: [
        GraphToolGroup([
          GraphToolButton(
            tooltip: 'Delete selection',
            icon: Icons.delete_outline,
            onPressed: graph.selection.isEmpty ? null : graph.deleteSelection,
          ),
          GraphToolButton(
            tooltip: 'Toggle node palette',
            icon: Icons.view_sidebar_outlined,
            selected: _showPalette,
            onPressed: () => setState(() => _showPalette = !_showPalette),
          ),
          GraphToolButton(
            tooltip: 'Show GLSL',
            icon: Icons.code,
            selected: _showGlsl,
            onPressed: () => setState(() => _showGlsl = !_showGlsl),
          ),
          GraphToolButton(
            tooltip: 'Preview selected node',
            icon: Icons.visibility_outlined,
            onPressed: graph.selection.nodes.length == 1 ? _previewNode : null,
          ),
        ]),
      ],
      toolbarEnd: [
        TextButton(
          style: graphToolbarButtonStyle,
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          style: graphToolbarButtonStyle,
          onPressed: _invalidFields.isEmpty ? _compile : null,
          icon: const Icon(Icons.check, size: 18),
          label: const Text('Compile & apply'),
        ),
      ],
      paletteOpen: _showPalette,
      palette: GraphNodeList(
        adapter: adapter,
        onSelected: (node) => _workspace.currentState?.insertNode(node),
      ),
      emptyHint: GraphEmptyHint(
        message: 'Pick a node on the left, or start from a finished shader.',
        action: 'Add a node',
        icon: Icons.add,
        onPressed: () => _workspace.currentState?.addNode(),
      ),
      inspectorBuilder: (workspace, onClose) => ShaderGraphInspector(
        key: ObjectKey(_session),
        adapter: adapter,
        workspace: workspace,
        onClose: onClose,
        onValidityChanged: (node, field, valid) => setState(() {
          if (valid) {
            _invalidFields.remove((node, field));
          } else {
            _invalidFields.add((node, field));
          }
        }),
      ),
      footer: switch (_result) {
        final result? => ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: ShaderCompilePanel(
            result: result,
            showGlsl: _showGlsl,
            onApply:
                result.isValid && _compiled != null && _invalidFields.isEmpty
                ? _apply
                : null,
          ),
        ),
        null => null,
      },
    );
  }
}

class _UnreadableShader extends StatelessWidget {
  const _UnreadableShader();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const ListTile(title: Text('Shader document could not be opened')),
      const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'The shader document is unsupported or malformed. Its saved data has '
          'not been changed.',
        ),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}
