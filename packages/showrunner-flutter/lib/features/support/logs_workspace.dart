import 'package:material_ui/material_ui.dart';

import '../../services/structured_logger.dart';
import '../../design_system/controls/controls.dart';

class LogsWorkspace extends StatefulWidget {
  const LogsWorkspace({super.key});

  @override
  State<LogsWorkspace> createState() => _LogsWorkspaceState();
}

class _LogsWorkspaceState extends State<LogsWorkspace> {
  LogLevel? _filter;

  @override
  Widget build(BuildContext context) {
    final logger = StructuredLogger.instance;
    return StreamBuilder<LogEntry>(
      stream: logger.stream,
      builder: (context, snapshot) {
        final logs = logger.logs
            .where((log) => _filter == null || log.level == _filter)
            .toList()
            .reversed
            .toList();
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                Text(
                  'Logs & Activity',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const Spacer(),
                SrDropdown<LogLevel?>(
                  value: _filter,
                  hint: const Text('Filter level'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('All Levels'),
                    ),
                    ...LogLevel.values.map(
                      (level) => DropdownMenuItem(
                        value: level,
                        child: Text(level.name.toUpperCase()),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() => _filter = value),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Add test log entry',
                  icon: const Icon(Icons.add_comment),
                  onPressed: () {
                    logger.info(
                      'manual',
                      'Manual log entry triggered at ${DateTime.now()}',
                    );
                    setState(() {});
                  },
                ),
                IconButton(
                  tooltip: 'Clear log history',
                  icon: const Icon(Icons.delete_sweep),
                  onPressed: () {
                    logger.clear();
                    setState(() {});
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (logs.isEmpty)
              const ListTile(
                leading: Icon(Icons.article_outlined),
                title: Text('No log entries recorded'),
              )
            else
              ...logs.map((log) {
                final color = switch (log.level) {
                  LogLevel.debug => Colors.grey,
                  LogLevel.info => Colors.blue,
                  LogLevel.warning => Colors.orange,
                  LogLevel.error => Colors.redAccent,
                };
                return Card(
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.circle, color: color, size: 12),
                    title: Text('[${log.category}] ${log.message}'),
                    subtitle: Text(
                      '${log.timestamp.toIso8601String().substring(11, 19)} · Level: ${log.level.name.toUpperCase()}',
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}
