import 'dart:convert';
import 'dart:io';
import '../domain/chat/chat_command.dart';
import '../domain/chat/command_counters.dart';
import 'filesystem/atomic_file.dart';
import 'filesystem/safe_path.dart';
import 'sqlite_command_counter_store.dart';

final class CommandRepository {
  CommandRepository(this.directory);
  final Directory directory;

  Future<List<ChatCommand>> load() async {
    final file = await containedFile(directory, ['chat-commands.json']);
    if (!await file.exists()) return [];
    final data = jsonDecode(await file.readAsString());
    if (data is! Map || data['version'] != 1 || data['commands'] is! List) {
      throw const FormatException('Unsupported chat command document.');
    }
    return (data['commands'] as List)
        .map((c) => ChatCommand.fromJson(Map<String, dynamic>.from(c as Map)))
        .toList();
  }

  Future<void> save(List<ChatCommand> commands) async {
    final file = await containedFile(directory, ['chat-commands.json']);
    await withFileLock('${file.path}.transaction', () async {
      await load(); // Reject unsupported documents changed while the workspace was open.
      await writeAtomicText(
        file,
        jsonEncode({
          'version': 1,
          'commands': commands.map((c) => c.toJson()).toList(),
        }),
      );
    });
  }

  late final SqliteCommandCounterStore counterStore = SqliteCommandCounterStore(
    directory,
  );
  Future<Map<String, CommandCounters>> loadCounters() => counterStore.load();
  Future<void> saveCounters(Map<String, CommandCounters> counters) =>
      counterStore.replace(counters);
  Future<void> close() => counterStore.close();
}
