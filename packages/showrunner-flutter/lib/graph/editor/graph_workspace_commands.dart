import 'package:sai_nodes/sai_nodes.dart' show ConnectionRouting;
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../controller/graph_arrange.dart';

/// What the toolbar and the inspector may ask of the workspace around them.
abstract interface class GraphWorkspaceCommands {
  GraphController get graph;
  bool get inspectorOpen;
  bool get snapping;
  ConnectionRouting get routing;

  Future<void> addNode();
  Future<void> findNode();
  void fitGraph();
  void zoom(double factor);
  void resetZoom();
  void toggleSnapping();
  void setRouting(ConnectionRouting value);
  void arrange(GraphArrangement arrangement);
  void group();
  void fitGroup(String id);
  void focusNode(String spaceId, String nodeId);
  Future<void> toggleInspector();
  void showError(Object error);
}
