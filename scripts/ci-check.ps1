param(
  [ValidateSet('All', 'Scripts', 'Flutter', 'Parity')]
  [string]$Stage = 'All',
  [ValidateRange(1, 16)][int]$TestShard = 1,
  [ValidateRange(1, 16)][int]$TestShards = 1,
  [switch]$Integration,
  [switch]$Visual
)

$ErrorActionPreference = 'Stop'
if ($TestShard -gt $TestShards) { throw "Test shard $TestShard does not exist in $TestShards shards." }
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$yarnScript = Join-Path $repoRoot '.yarn\releases\yarn-4.1.0.cjs'
function Invoke-Check {
  param([string]$Command, [string[]]$Arguments)
  Get-Command $Command -ErrorAction Stop | Out-Null
  $previousPreference = $ErrorActionPreference
  try {
    $ErrorActionPreference = 'Continue'
    & $Command @Arguments
    $checkExit = $LASTEXITCODE
  } finally { $ErrorActionPreference = $previousPreference }
  if ($checkExit -ne 0) { throw "Check failed ($checkExit): $Command $($Arguments -join ' ')" }
}
Push-Location $repoRoot
try {
  if ($Stage -in @('All', 'Scripts')) {
    Invoke-Check node @('tools/check-docs.mjs')
    Invoke-Check node @('tools/verify-local-version.mjs')
    Invoke-Check node @('tools/release/prepare.mjs', '--check')
    foreach ($check in @('overlay:test', 'overlay:typecheck', 'overlay:verify-no-vue', 'overlay:generate', 'overlay:build')) {
      Invoke-Check node @($yarnScript, $check)
    }
    Invoke-Check git @('diff', '--exit-code', '--',
      'packages/showrunner-obs-overlay/src/generated',
      'packages/showrunner-flutter/assets/overlay_widgets.generated.json',
      'packages/showrunner-flutter/lib/plugins/overlays/overlay_widget_catalog.generated.dart',
      'packages/showrunner-flutter/lib/plugins/overlays/overlay_protocol.generated.dart',
      'packages/showrunner-flutter/lib/plugins/remote/remote_protocol.generated.dart',
      'libs/showrunner-overlay-core/src/generated')
  }
  if ($Stage -in @('All', 'Flutter')) {
    Push-Location packages/showrunner-flutter
    try {
      Invoke-Check flutter @('pub', 'get', '--enforce-lockfile')
      # Formatting and analysis cover the whole package, so one shard is enough.
      if ($TestShard -eq 1) {
        Invoke-Check dart @('format', '--output=none', '--set-exit-if-changed', 'lib', 'test', 'tool', 'integration_test')
        Invoke-Check flutter @('analyze', '--no-pub', '--fatal-infos')
      }
      $testFiles = @()
      if ($TestShards -gt 1) {
        # flutter test --total-shards still compiles every file on every runner.
        $all = @(Get-ChildItem test -Recurse -File -Filter '*_test.dart' | ForEach-Object {
          (Resolve-Path -Relative $_.FullName).Substring(2).Replace('\', '/')
        } | Sort-Object)
        $testFiles = @(for ($i = $TestShard - 1; $i -lt $all.Count; $i += $TestShards) { $all[$i] })
        Write-Host "Test shard $TestShard/${TestShards}: $($testFiles.Count) of $($all.Count) files"
        if (($testFiles -join ' ').Length -gt 7500) { throw 'Shard exceeds the Windows command length; increase TestShards.' }
      }
      $flutterReportDirectory = Join-Path $repoRoot '.tmp/ci'
      New-Item -ItemType Directory -Force -Path $flutterReportDirectory | Out-Null
      $flutterReportFile = Join-Path $flutterReportDirectory 'flutter-tests.jsonl'
      Invoke-Check flutter (@('test', '--no-pub', '--file-reporter', "json:$flutterReportFile") + $testFiles)
    } finally { Pop-Location }
  }
  if ($Stage -in @('All', 'Parity')) {
    Invoke-Check node @($yarnScript, 'parity:check')
    # The check rewrites its report; a stale committed copy must fail.
    Invoke-Check git @('diff', '--exit-code', '--', 'docs/parity.json')
    Invoke-Check node @($yarnScript, 'parity:product')
  }
  if ($Stage -eq 'All') {
    Invoke-Check node @('tools/overlay_registry/transport-browser-smoke.mjs')
  }
  if ($Integration) {
    $integrationArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', './scripts/test-flutter-integration.ps1')
    if ($Visual) { $integrationArgs += @('-CaptureDirectory', '.tmp/visual/flutter') }
    Invoke-Check powershell $integrationArgs
  }
  if ($Visual) {
    if (-not $Integration) {
      Invoke-Check powershell @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', './scripts/capture-flutter-visual.ps1', '-OutputDirectory', '.tmp/visual/flutter')
    }
    Invoke-Check node @($yarnScript, 'visual:compare:catalog', '--actual-root=.tmp/visual/flutter')
    Invoke-Check node @($yarnScript, 'visual:regression', '--actual-root=.tmp/visual/flutter')
  }
} finally { Pop-Location }
