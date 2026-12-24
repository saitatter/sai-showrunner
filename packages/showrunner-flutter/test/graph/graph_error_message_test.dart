import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/graph/editor/graph_error_message.dart';

void main() {
  test('rejected connections explain what is wrong', () {
    expect(
      graphErrorMessage('Transaction rejected: type-mismatch'),
      contains('different types'),
    );
    expect(
      graphErrorMessage('Transaction rejected: unknown, max-connections'),
      contains('all the connections'),
    );
  });

  test('other errors keep their reason without technical prefixes', () {
    expect(
      graphErrorMessage(StateError('Subgraph changed.')),
      'Subgraph changed.',
    );
    expect(
      graphErrorMessage('Bad state: Bad state: Too many rounds.'),
      'Too many rounds.',
    );
    expect(
      graphErrorMessage(Exception('internal')),
      contains('Check the configuration'),
    );
  });
}
