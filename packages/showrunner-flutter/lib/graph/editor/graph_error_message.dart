/// Explains a rejected edit. The canvas reports rejected transactions as text
/// that ends with diagnostic codes.
String graphErrorMessage(Object error) {
  final text = '$error';
  const rejected = 'Transaction rejected: ';
  if (text.startsWith(rejected)) {
    for (final code in text.substring(rejected.length).split(', ')) {
      if (_reasons[code] case final reason?) return reason;
    }
  }
  final reason = text.replaceFirst(
    RegExp(r'^((Bad state|Invalid argument\(s\)): )+'),
    '',
  );
  return reason != text
      ? reason
      : 'The graph could not be changed. Check the configuration and retry.';
}

const _reasons = {
  'type-mismatch':
      'These ports hold different types of values. Convert the value first or '
      'connect ports of the same type.',
  'port-kind-mismatch':
      'A flow port cannot be connected to a value port. Connect ports of the '
      'same kind.',
  'wrong-port-direction': 'Connect an output to an input.',
  'max-connections': 'This port already has all the connections it accepts.',
  'self-connection': 'This node cannot be connected to itself.',
  'missing-source-port': 'The port this connection starts from is gone.',
  'missing-target-port': 'The port this connection leads to is gone.',
};
