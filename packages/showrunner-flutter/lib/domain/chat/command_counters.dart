final class CommandCounters {
  CommandCounters({
    this.accepted = 0,
    this.dispatched = 0,
    this.failed = 0,
    Map<String, int> users = const {},
  }) : users = Map.of(users);
  int accepted, dispatched, failed;
  final Map<String, int> users;
  Map<String, dynamic> toJson() => {
    'accepted': accepted,
    'dispatched': dispatched,
    'failed': failed,
    'users': users,
  };
  factory CommandCounters.fromJson(Map<String, dynamic> data) {
    final counters = CommandCounters(
      accepted: data['accepted'] as int,
      dispatched: data['dispatched'] as int,
      failed: data['failed'] as int,
      users: Map<String, int>.from(data['users'] as Map),
    );
    if ([
      counters.accepted,
      counters.dispatched,
      counters.failed,
      ...counters.users.values,
    ].any((v) => v < 0)) {
      throw const FormatException('Invalid command counters.');
    }
    return counters;
  }
}
