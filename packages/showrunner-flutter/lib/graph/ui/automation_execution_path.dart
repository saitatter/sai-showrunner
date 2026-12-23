import 'package:material_ui/material_ui.dart';
import '../../design_system/tokens/tokens.dart';
import '../../runtime/execution_trace.dart';
import '../execution/showrunner_execution_visual_adapter.dart';
import 'automation_inspector_card.dart';

/// Steps of the run shown on the canvas, in the order they started. Listens to
/// traces itself so running a graph does not rebuild the authoring fields.
class AutomationExecutionPath extends StatefulWidget {
  const AutomationExecutionPath({
    super.key,
    required this.execution,
    required this.labelOf,
    required this.onSelect,
  });
  final ShowrunnerExecutionVisualAdapter execution;
  final String Function(ExecutionNodeRef node) labelOf;
  final ValueChanged<ExecutionNodeRef> onSelect;

  @override
  State<AutomationExecutionPath> createState() =>
      _AutomationExecutionPathState();
}

class _AutomationExecutionPathState extends State<AutomationExecutionPath> {
  @override
  void initState() {
    super.initState();
    widget.execution.addListener(_changed);
  }

  @override
  void didUpdateWidget(AutomationExecutionPath old) {
    super.didUpdateWidget(old);
    if (old.execution == widget.execution) return;
    old.execution.removeListener(_changed);
    widget.execution.addListener(_changed);
  }

  @override
  void dispose() {
    widget.execution.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final runs = widget.execution.runs;
    final pinned = widget.execution.pinnedExecutionId;
    final run =
        runs.where((run) => run.info.executionId == pinned).firstOrNull ??
        runs.firstOrNull;
    if (run == null) return const SizedBox.shrink();
    final started = [
      for (final step in run.nodes.values)
        if (step.startedAt != null) step,
    ];
    // Steps can share a timestamp, so ties keep the order they were recorded.
    final steps = started.indexed.toList()
      ..sort((a, b) {
        final time = a.$2.startedAt!.compareTo(b.$2.startedAt!);
        return time != 0 ? time : a.$1.compareTo(b.$1);
      });
    return AutomationInspectorCard(
      title: 'Execution Path',
      icon: Icons.route_outlined,
      trailing: run.info.status.name,
      children: [
        if (steps.isEmpty)
          const Text(
            'No steps recorded.',
            style: TextStyle(color: ShowRunnerColors.textMuted),
          ),
        for (final (index, (_, step)) in steps.indexed)
          InkWell(
            mouseCursor: SystemMouseCursors.click,
            borderRadius: BorderRadius.circular(4),
            onTap: () => widget.onSelect(step.node),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 26,
                    child: Text(
                      '${index + 1}'.padLeft(2, '0'),
                      style: const TextStyle(
                        color: ShowRunnerColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.labelOf(step.node),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                        if (step.error case final error?)
                          Text(
                            error.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ShowRunnerColors.error,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    step.duration == null
                        ? step.status.name
                        : '${step.duration!.inMilliseconds} ms',
                    style: const TextStyle(
                      color: ShowRunnerColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
