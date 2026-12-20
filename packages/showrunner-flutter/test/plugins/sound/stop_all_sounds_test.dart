import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/sound/manifest.dart';
import 'package:showrunner_flutter/plugins/sound/output.dart';
import 'package:showrunner_flutter/runtime/expression.dart';

void main() {
  test('stopAllSounds aborts every active sound playback', () async {
    final aborted = <String>[];
    final activeCompleters = <String, Completer<bool>>{};
    final outputs = SoundOutputRegistry(defaultOutputId: 'default')
      ..register(
        CallbackSoundOutput(
          id: 'default',
          player: (request) {
            final completer = Completer<bool>();
            activeCompleters[request.playId!] = completer;
            return completer.future;
          },
          aborter: (playId) async {
            aborted.add(playId);
            activeCompleters.remove(playId)?.complete(false);
          },
        ),
      );

    final registry = DartPluginRegistry()
      ..register(createSoundPlugin(soundOutputs: outputs));
    await registry.start();
    addTearDown(registry.close);

    final first = registry.invokeAction('sound', 'sound', {
      'sound': 'a.wav',
      'volume': 100,
      'startTime': 0,
    }, context: EvaluationContext());
    final second = registry.invokeAction('sound', 'sound', {
      'sound': 'b.wav',
      'volume': 100,
      'startTime': 0,
    }, context: EvaluationContext());
    await Future<void>.delayed(Duration.zero);

    final stopped = await registry.invokeAction(
      'sound',
      'stopAllSounds',
      {},
      context: EvaluationContext(),
    );
    await Future.wait([first, second]);

    expect(stopped, {'stopped': 2});
    expect(aborted, hasLength(2));
  });
}
