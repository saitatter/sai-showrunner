/// Public trace facade. Domain types, bounded retention and projection inputs
/// remain independent from Flutter and persisted authoring documents.
library;

export 'trace/models.dart';
export 'trace/events.dart';
export 'trace/snapshots.dart';
export 'trace/sink.dart';
export 'trace/session.dart';
export 'trace/service.dart';
export 'trace/redaction.dart'
    show TraceValuePolicy, SanitizedExecutionResult, sanitizeExecutionResult;
