import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/components/data_inputs/data_input.dart';
import 'package:showrunner_flutter/plugins/os/manifest.dart';
import 'package:showrunner_flutter/plugins/os/contracts.dart';

void main() {
  test('decodes OS actions into typed configurations', () {
    final plugin = createOsPlugin();
    final powershell = plugin.actions
        .firstWhere((action) => action.actionId.value == 'powershell')
        .decodeConfig({'command': 'Get-Date'});
    expect(powershell, isA<OsPowerShellConfig>());
    expect((powershell as OsPowerShellConfig).command, 'Get-Date');

    final launch = plugin.actions
        .firstWhere((action) => action.actionId.value == 'launch')
        .decodeConfig({
          'application': 'showrunner.exe',
          'args': ['--safe-mode'],
          'ignoreIfRunning': false,
        });
    expect(launch, isA<OsLaunchProcessConfig>());
    expect((launch as OsLaunchProcessConfig).args, ['--safe-mode']);
    expect(launch.ignoreIfRunning, isFalse);
  });

  test('exposes Flutter configuration for OS actions', () {
    final plugin = createOsPlugin();
    final powershell = plugin.actions.firstWhere(
      (action) => action.actionId.value == 'powershell',
    );
    final launch = plugin.actions.firstWhere(
      (action) => action.actionId.value == 'launch',
    );

    expect(powershell.configSchema?.fields.map((field) => field.key), [
      'command',
      'input',
      'cwd',
    ]);
    expect(
      powershell.configSchema?.fields.first.kind,
      DartDataInputKind.multilineText,
    );
    expect(launch.configSchema?.fields.map((field) => field.key), [
      'application',
      'dir',
      'args',
      'ignoreIfRunning',
    ]);
    expect(launch.configSchema?.fields.last.defaultValue, isTrue);
  });

  test('PowerShell input is data and the working directory is used', () async {
    final root = await Directory.systemTemp.createTemp('os-powershell-');
    addTearDown(() => root.delete(recursive: true));
    final result =
        await createOsPlugin().actions
                .firstWhere((action) => action.actionId.value == 'powershell')
                .invokeFromRuntime({
                  'command':
                      r'Write-Output $env:SHOWRUNNER_INPUT; Write-Output (Get-Location).Path',
                  'input': r"'; Write-Output $(1+1) #",
                  'cwd': root.path,
                }, EvaluationContext())
            as Map;
    final output = result['processOutput'] as String;
    expect(output, contains(r"'; Write-Output $(1+1) #"));
    expect(output, contains(root.uri.pathSegments.lastWhere((s) => s != '')));
  }, skip: !Platform.isWindows);

  test('shell characters cannot reach cmd through launch arguments', () async {
    await expectLater(
      createOsPlugin().actions
          .firstWhere((action) => action.actionId.value == 'launch')
          .invokeFromRuntime({
            'application': 'showrunner-missing-app',
            'args': ['x&echo injected'],
            'ignoreIfRunning': false,
          }, EvaluationContext()),
      throwsArgumentError,
    );
  });
}
