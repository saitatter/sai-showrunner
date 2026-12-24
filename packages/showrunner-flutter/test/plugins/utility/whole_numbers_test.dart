import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/random/manifest.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/showrunner/manifest.dart';
import 'package:showrunner_flutter/runtime/expression.dart';

void main() {
  test('whole results are shown without a decimal point', () async {
    final registry = DartPluginRegistry()
      ..register(createShowRunnerPlugin())
      ..register(createRandomPlugin());
    addTearDown(registry.close);
    Future<Object?> value(
      String plugin,
      String action,
      RuntimeMap config,
    ) async =>
        ((await registry.invokeAction(plugin, action, config))!
            as Map)['value'];
    Future<Object?> math(String operation, num a, num b) =>
        value('ShowRunner', 'math', {'operation': operation, 'a': a, 'b': b});

    expect('${await math('add', 2, 3)}', '5');
    expect('${await math('round', 2.6, 0)}', '3');
    expect('${await math('divide', 5, 2)}', '2.5');
    expect('${await value('random', 'random', {'min': 5, 'max': 5})}', '5');
    expect(
      await value('ShowRunner', 'convertNumberToString', {'value': 5.0}),
      '5',
    );
    final context = EvaluationContext(contextState: {'a': 5.0, 'b': 5.5});
    expect(interpolateRuntimeValue('{{ a }} / {{ b }}', context), '5 / 5.5');
  });

  test('min and max compare every value', () {
    Object? call(String name, List<num> values) => evaluateExpression({
      'type': 'call',
      'fn': name,
      'args': [
        for (final value in values) {'type': 'literal', 'value': value},
      ],
    }, EvaluationContext());
    expect(call('min', [1, 5, 9]), 1);
    expect(call('max', [9, 5, 1]), 9);
  });
}
