param(
  [string]$Version = '',
  [string]$OutputDirectory = 'release',
  [int]$BuildNumber = 0,
  [switch]$SkipSmoke,
  [switch]$RequireBundledYouTubeClient,
  [switch]$RequireInstaller,
  [switch]$SignWindowsBundle,
  [switch]$RequireWindowsSignature
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Version)) {
  $manifestPath = Join-Path $PSScriptRoot '..\package.json'
  $Version = (Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json).version
}

Push-Location (Join-Path $PSScriptRoot '..\packages\showrunner-flutter')
try {
  if ($RequireBundledYouTubeClient -and
      [string]::IsNullOrWhiteSpace($env:SHOWRUNNER_YOUTUBE_CLIENT_ID)) {
    throw 'A bundled YouTube OAuth client ID is required for a release build.'
  }

  if ($BuildNumber -eq 0) {
    $versionLine = Get-Content -LiteralPath pubspec.yaml | Where-Object { $_ -match '^version:' }
    if ($versionLine -match '\+(\d+)') { $BuildNumber = [int]$Matches[1] }
  }
  if ($BuildNumber -lt 1 -or $BuildNumber -gt 65535) { throw 'Invalid Windows build number.' }
  if ($Version -notmatch '^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$') { throw 'Invalid release version.' }
  $nativeVersion = ($Version -split '-')[0]
  $dartDefines = @()
  $dartDefines += "--dart-define=SHOWRUNNER_VERSION=$Version"
  if (-not [string]::IsNullOrWhiteSpace($env:SHOWRUNNER_YOUTUBE_CLIENT_ID)) {
    $dartDefines += "--dart-define=SHOWRUNNER_YOUTUBE_CLIENT_ID=$($env:SHOWRUNNER_YOUTUBE_CLIENT_ID)"
  }
  if (-not [string]::IsNullOrWhiteSpace($env:SHOWRUNNER_YOUTUBE_CLIENT_SECRET)) {
    $dartDefines += "--dart-define=SHOWRUNNER_YOUTUBE_CLIENT_SECRET=$($env:SHOWRUNNER_YOUTUBE_CLIENT_SECRET)"
  }

  flutter build windows --release --build-name=$nativeVersion --build-number=$BuildNumber @dartDefines
  if ($LASTEXITCODE -ne 0) { throw "Flutter release build failed with exit code $LASTEXITCODE." }
  $bundle = Join-Path (Get-Location) 'build\windows\x64\runner\Release'
  if (-not (Test-Path $bundle)) {
    throw "Flutter Windows bundle was not produced at $bundle"
  }

  $bundleExecutable = Get-Item -LiteralPath (Join-Path $bundle 'showrunner_flutter.exe')
  $actualVersion = ($bundleExecutable.VersionInfo.ProductVersion -split '\+')[0]
  $expectedVersion = $nativeVersion
  if ($actualVersion -ne $expectedVersion) {
    throw "Flutter executable version $actualVersion does not match release version $expectedVersion."
  }

  if ($SignWindowsBundle -or $RequireWindowsSignature) {
    & (Join-Path $PSScriptRoot 'sign-flutter-windows.ps1') `
      -BundlePath $bundle `
      -RequireSignature:($SignWindowsBundle -or $RequireWindowsSignature)
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }

  $requiredBundlePaths = @(
    'showrunner_flutter.exe',
    'flutter_windows.dll',
    'libmpv-2.dll',
    'media_kit_libs_windows_audio_plugin.dll',
    'universal_ble_plugin.dll',
    'data\flutter_assets'
  )
  $missingBundlePaths = @(
    $requiredBundlePaths |
      Where-Object { -not (Test-Path -LiteralPath (Join-Path $bundle $_)) }
  )
  if ($missingBundlePaths.Count -gt 0) {
    throw "Flutter Windows bundle is missing required files: $($missingBundlePaths -join ', ')"
  }

  $overlaySource = Join-Path (Get-Location) '..\showrunner-obs-overlay\dist\obs-overlay'
  if (-not (Test-Path -LiteralPath $overlaySource)) {
    throw "Browser overlay build is missing at $overlaySource. Run 'yarn overlay:build' before packaging."
  }
  Copy-Item -LiteralPath $overlaySource -Destination (Join-Path $bundle 'obs-overlay') -Recurse -Force
  if (-not (Test-Path -LiteralPath (Join-Path $bundle 'obs-overlay\overlay.html'))) {
    throw "Browser overlay was not copied into the Windows bundle."
  }

  $outputRoot = Join-Path (Get-Location) "..\..\$OutputDirectory"
  New-Item -ItemType Directory -Force -Path $outputRoot | Out-Null
  $archive = Join-Path $outputRoot "ShowRunner-Flutter-windows-$Version.zip"
  if (Test-Path $archive) {
    Remove-Item -Force $archive
  }
  Compress-Archive -Path (Join-Path $bundle '*') -DestinationPath $archive
  Write-Host "Created $archive"

  $repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
  $innoScript = Join-Path $PSScriptRoot 'installer\showrunner.iss'
  $isccPath = @(
    (Get-Command iscc -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
    'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
    'C:\Program Files\Inno Setup 6\ISCC.exe'
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1

  $installerPath = $null
  if ($isccPath) {
    Write-Host "Building Windows installer with Inno Setup ($isccPath)"
    $numericVersion = "$nativeVersion.$BuildNumber"
    & $isccPath `
      "/DAppVersion=$Version" `
      "/DAppNumericVersion=$numericVersion" `
      "/DBundleDir=$bundle" `
      "/DOutputDir=$outputRoot" `
      "/DRepoRoot=$repoRoot" `
      $innoScript
    if ($LASTEXITCODE -ne 0) {
      throw "Inno Setup installer compilation failed with exit code $LASTEXITCODE."
    }
    $installerPath = Join-Path $outputRoot "ShowRunner-Flutter-windows-$Version-setup.exe"
    if (-not (Test-Path -LiteralPath $installerPath)) {
      throw "Expected Windows installer was not created at $installerPath"
    }
    Write-Host "Created $installerPath"
  } elseif ($RequireInstaller) {
    throw 'Inno Setup (ISCC.exe) is required to build the Windows installer.'
  } else {
    Write-Host 'Inno Setup (ISCC.exe) not found; skipping Windows installer build.'
  }

  $hashTargets = @($archive)
  if ($installerPath) {
    $hashTargets += $installerPath
  }
  $checksumLines = foreach ($target in $hashTargets) {
    $hash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $([IO.Path]::GetFileName($target))"
  }
  $checksumFile = Join-Path $outputRoot "ShowRunner-Flutter-windows-$Version-SHA256SUMS.txt"
  [IO.File]::WriteAllText($checksumFile, ($checksumLines -join "`n") + "`n", (New-Object System.Text.UTF8Encoding($false)))
  Write-Host "Created $checksumFile"

  if (-not $SkipSmoke) {
    $smokeScenarios = @(
      'startup',
      'first-run',
      'automation',
      'workflow',
      'profile',
      'integrations',
      'overlays',
      'updates'
    )
    foreach ($scenario in $smokeScenarios) {
      & (Join-Path $PSScriptRoot 'smoke-flutter-windows.ps1') `
        -ArchivePath $archive `
        -Configuration Release `
        -Scenario $scenario
      if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }

    Write-Host "Running local Windows updater install/rollback smoke"
    $updateSmokeArgs = @("--bundle=$bundle")
    if ($SignWindowsBundle -or $RequireWindowsSignature) {
      $updateSmokeArgs += '--require-signature'
    }
    $dartExecutable = (Get-Command dart -ErrorAction Stop).Source
    $previousErrorPreference = $ErrorActionPreference
    try {
      # Dart build-hook diagnostics on stderr are not failures in PowerShell 5.
      $ErrorActionPreference = 'Continue'
      & $dartExecutable run tool/update_smoke.dart @updateSmokeArgs
      $updaterExitCode = $LASTEXITCODE
    } finally {
      $ErrorActionPreference = $previousErrorPreference
    }
    if ($updaterExitCode -ne 0) {
      throw "Packaged updater proof failed with exit code $updaterExitCode."
    }

    if ($installerPath) {
      Write-Host "Running Windows installer silent install, startup and uninstall smoke"
      $installRoot = Join-Path ([IO.Path]::GetTempPath()) "showrunner-installer-smoke-$([guid]::NewGuid().ToString('N'))"
      try {
        $installProc = Start-Process -FilePath $installerPath -ArgumentList @(
          '/VERYSILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART',
          '/CURRENTUSER',
          "/DIR=$installRoot"
        ) -Wait -PassThru
        if ($installProc.ExitCode -ne 0) {
          throw "Windows installer silent install failed with exit code $($installProc.ExitCode)."
        }
        $installedExe = Join-Path $installRoot 'showrunner_flutter.exe'
        if (-not (Test-Path -LiteralPath $installedExe)) {
          throw "Installed executable missing after silent install: $installedExe"
        }
        & (Join-Path $PSScriptRoot 'smoke-flutter-windows.ps1') `
          -ExecutablePath $installedExe `
          -Configuration Release `
          -Scenario startup
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

        $uninstaller = Join-Path $installRoot 'unins000.exe'
        if (-not (Test-Path -LiteralPath $uninstaller)) {
          throw "Uninstaller missing after silent install: $uninstaller"
        }
        $uninstallProc = Start-Process -FilePath $uninstaller -ArgumentList @(
          '/VERYSILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART'
        ) -Wait -PassThru
        if ($uninstallProc.ExitCode -ne 0) {
          throw "Windows silent uninstall failed with exit code $($uninstallProc.ExitCode)."
        }
      } finally {
        Remove-Item -LiteralPath $installRoot -Recurse -Force -ErrorAction SilentlyContinue
      }
    }
  }
}
finally {
  Pop-Location
}
