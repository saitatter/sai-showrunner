import 'package:material_ui/material_ui.dart';
import '../execution/showrunner_execution_visual_adapter.dart';
import '../../design_system/controls/controls.dart';
import '../../runtime/execution_trace.dart';

/// Listens to runtime traces without rebuilding authoring controls.
class AutomationExecutionBar extends StatefulWidget {
  const AutomationExecutionBar({super.key, required this.execution});
  final ShowrunnerExecutionVisualAdapter execution;
  @override
  State<AutomationExecutionBar> createState() => _AutomationExecutionBarState();
}

class _AutomationExecutionBarState extends State<AutomationExecutionBar> {
  @override
  void initState() {
    super.initState();
    widget.execution.addListener(_changed);
  }

  @override
  void didUpdateWidget(AutomationExecutionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.execution != widget.execution) {
      oldWidget.execution.removeListener(_changed);
      widget.execution.addListener(_changed);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.execution.removeListener(_changed);
    super.dispose();
  }

  static String _describe(ExecutionTraceRunInfo run) {
    final started = run.startedAt.toLocal(), now = DateTime.now();
    String two(int value) => '$value'.padLeft(2, '0');
    final sameDay =
        started.year == now.year &&
        started.month == now.month &&
        started.day == now.day;
    return [
      switch (run.status) {
        ExecutionTraceRunStatus.starting => 'Starting',
        ExecutionTraceRunStatus.running => 'Running',
        ExecutionTraceRunStatus.completed => 'Completed',
        ExecutionTraceRunStatus.aborted => 'Stopped',
        ExecutionTraceRunStatus.error => 'Failed',
      },
      if (!sameDay) '${started.year}-${two(started.month)}-${two(started.day)}',
      '${two(started.hour)}:${two(started.minute)}:${two(started.second)}',
      if (run.mode == ExecutionTraceMode.test) 'Test run',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final execution = widget.execution;
    final runs = execution.runs;
    if (runs.isEmpty) return const SizedBox.shrink();
    final pinned = execution.pinnedExecutionId;
    return Row(
      children: [
        const SizedBox(width: 8),
        const Text('Execution: '),
        Expanded(
          child: SrDropdown<String>(
            isExpanded: true,
            underline: const SizedBox.shrink(),
            value:
                pinned != null &&
                    runs.any((run) => run.info.executionId == pinned)
                ? pinned
                : '',
            items: [
              const DropdownMenuItem(value: '', child: Text('Latest run')),
              for (final run in runs)
                DropdownMenuItem(
                  value: run.info.executionId,
                  child: Text(
                    _describe(run.info),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) => execution.pin(value == '' ? null : value),
          ),
        ),
      ],
    );
  }
}
