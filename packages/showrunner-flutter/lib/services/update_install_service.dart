import 'dart:io';

import '../persistence/filesystem/atomic_file.dart';
import '../persistence/filesystem/safe_path.dart';

typedef UpdateProcessLauncher =
    Future<void> Function(File script, List<String> arguments);
typedef UpdatePlatformCheck = bool Function();

/// A helper waiting for ShowRunner to exit before it changes any files.
final class PendingUpdateInstall {
  const PendingUpdateInstall(this._script);
  final File _script;

  /// The helper requires its own script file after the wait, so removing it
  /// keeps a cancelled restart from installing when the user quits later.
  Future<void> cancel() async {
    if (await _script.exists()) await _script.delete();
  }
}

final class UpdateInstallService {
  const UpdateInstallService({
    this.launcher = _launchPowerShell,
    this.isWindows = _isWindows,
  });

  final UpdateProcessLauncher launcher;
  final UpdatePlatformCheck isWindows;

  Future<PendingUpdateInstall> install(
    File artifact, {
    required File executable,
    required Directory installDirectory,
    required Directory rollbackDirectory,
    Directory? dataDirectory,
    String backupVersion = 'unknown',
    String newVersion = '',
    int? processId,
  }) async {
    if (!isWindows()) {
      throw UnsupportedError('Windows update installation is unavailable.');
    }
    if (!await artifact.exists() ||
        !artifact.path.toLowerCase().endsWith('.zip')) {
      throw const FormatException(
        'The update artifact must be an existing ZIP.',
      );
    }
    if (!await executable.exists()) {
      throw const FileSystemException(
        'The current ShowRunner executable was not found.',
      );
    }
    if (!await installDirectory.exists()) {
      throw const FileSystemException(
        'The ShowRunner install directory was not found.',
      );
    }
    final preserved = await _preservedEntry(installDirectory, dataDirectory);
    await _validateRollbackDirectory(
      installDirectory,
      rollbackDirectory,
      preserved,
    );
    await _requireWritable(installDirectory);
    await rollbackDirectory.create(recursive: true);

    final script = File(
      '${Directory.systemTemp.path}/showrunner-update-${DateTime.now().microsecondsSinceEpoch}.ps1',
    );
    await writeAtomicText(script, _updateScript);
    try {
      await launcher(script, [
        '-Mode',
        'Install',
        ..._preserveArguments(preserved),
        if (newVersion.isNotEmpty) ...['-NewVersion', newVersion],
        '-ArchivePath',
        artifact.absolute.path,
        '-InstallDirectory',
        installDirectory.absolute.path,
        '-RollbackDirectory',
        rollbackDirectory.absolute.path,
        '-BackupVersion',
        backupVersion,
        '-ExecutablePath',
        executable.absolute.path,
        '-ProcessId',
        (processId ?? pid).toString(),
      ]);
      return PendingUpdateInstall(script);
    } on Object {
      if (await script.exists()) await script.delete();
      rethrow;
    }
  }

  Future<PendingUpdateInstall> rollback({
    required File executable,
    required Directory installDirectory,
    required Directory rollbackDirectory,
    Directory? dataDirectory,
    int? processId,
  }) async {
    if (!isWindows()) {
      throw UnsupportedError('Windows update installation is unavailable.');
    }
    if (!await executable.exists()) {
      throw const FileSystemException(
        'The current ShowRunner executable was not found.',
      );
    }
    if (!await installDirectory.exists()) {
      throw const FileSystemException(
        'The ShowRunner install directory was not found.',
      );
    }
    if (!await rollbackDirectory.exists()) {
      throw const FileSystemException(
        'No ShowRunner rollback backup was found.',
      );
    }
    if (!await File('${rollbackDirectory.path}/manifest.json').exists()) {
      throw const FileSystemException(
        'The ShowRunner rollback backup is incomplete.',
      );
    }
    final preserved = await _preservedEntry(installDirectory, dataDirectory);
    await _validateRollbackDirectory(
      installDirectory,
      rollbackDirectory,
      preserved,
    );
    await _requireWritable(installDirectory);

    final script = File(
      '${Directory.systemTemp.path}/showrunner-rollback-${DateTime.now().microsecondsSinceEpoch}.ps1',
    );
    await writeAtomicText(script, _updateScript);
    try {
      await launcher(script, [
        '-Mode',
        'Rollback',
        ..._preserveArguments(preserved),
        '-InstallDirectory',
        installDirectory.absolute.path,
        '-RollbackDirectory',
        rollbackDirectory.absolute.path,
        '-ExecutablePath',
        executable.absolute.path,
        '-ProcessId',
        (processId ?? pid).toString(),
      ]);
      return PendingUpdateInstall(script);
    } on Object {
      if (await script.exists()) await script.delete();
      rethrow;
    }
  }
}

/// Portable builds keep user data inside the install directory. Returns the
/// top-level entry holding it, which the helper must never clear or copy.
Future<String?> _preservedEntry(
  Directory installDirectory,
  Directory? dataDirectory,
) async {
  if (dataDirectory == null) return null;
  final install = await canonicalPath(installDirectory.path);
  final data = await canonicalPath(dataDirectory.path);
  if (Platform.isWindows
      ? install.toLowerCase() == data.toLowerCase()
      : install == data) {
    throw ArgumentError('User data must not share the install directory.');
  }
  if (!pathIsWithin(install, data)) return null;
  final entry = data
      .substring(install.length)
      .split(RegExp(r'[\\/]'))
      .firstWhere((segment) => segment.isNotEmpty);
  if (entry.toLowerCase() == 'data') {
    throw ArgumentError('User data must not share the application data.');
  }
  return entry;
}

List<String> _preserveArguments(String? preserved) => preserved == null
    ? const []
    : ['-PreserveName', preserved, '-RelaunchArguments', '--portable'];

Future<void> _requireWritable(Directory directory) async {
  final probe = File('${directory.path}/.showrunner-update-$pid');
  try {
    await probe.writeAsString('');
    await probe.delete();
  } on FileSystemException {
    throw const FileSystemException(
      'ShowRunner cannot write to its install directory. Use the setup file '
      'from the release page to update this installation.',
    );
  }
}

Future<void> _validateRollbackDirectory(
  Directory installDirectory,
  Directory rollbackDirectory,
  String? preserved,
) async {
  final installPath = await canonicalPath(installDirectory.path);
  final rollbackPath = await canonicalPath(rollbackDirectory.path);
  final same = Platform.isWindows
      ? installPath.toLowerCase() == rollbackPath.toLowerCase()
      : installPath == rollbackPath;
  final insidePreserved =
      preserved != null &&
      pathIsWithin(
        await canonicalPath('${installDirectory.path}/$preserved'),
        rollbackPath,
      );
  if (same ||
      (pathIsWithin(installPath, rollbackPath) && !insidePreserved) ||
      pathIsWithin(rollbackPath, installPath)) {
    throw ArgumentError(
      'The rollback and install directories must be disjoint.',
    );
  }
  if (Directory(installPath).parent.path == installPath ||
      Directory(rollbackPath).parent.path == rollbackPath) {
    throw ArgumentError('An update directory must not be a filesystem root.');
  }
}

bool _isWindows() => Platform.isWindows;

Future<void> _launchPowerShell(File script, List<String> arguments) async {
  await Process.start('powershell.exe', [
    '-NoProfile',
    '-NonInteractive',
    '-ExecutionPolicy',
    'Bypass',
    '-File',
    script.path,
    ...arguments,
  ], mode: ProcessStartMode.detached);
}

const _updateScript = r'''
param(
  [ValidateSet("Install", "Rollback")][string]$Mode = "Install",
  [string]$ArchivePath,
  [Parameter(Mandatory = $true)][string]$InstallDirectory,
  [Parameter(Mandatory = $true)][string]$RollbackDirectory,
  [string]$BackupVersion = "unknown",
  [string]$NewVersion = "",
  [string]$PreserveName = "",
  [string]$RelaunchArguments = "",
  [Parameter(Mandatory = $true)][string]$ExecutablePath,
  [Parameter(Mandatory = $true)][int]$ProcessId
)

$ErrorActionPreference = 'Stop'
$staging = Join-Path ([IO.Path]::GetTempPath()) "showrunner-update-$([guid]::NewGuid().ToString('N'))"
$backupReady = $false
$errorLog = "$RollbackDirectory-error.txt"

# Portable user data and the Inno Setup uninstaller belong to the installation,
# not to the application bundle being replaced.
function Test-Preserved($Item) {
  return ($PreserveName -and $Item.Name -eq $PreserveName) -or
    $Item.Name -match '^unins\d{3}\.(exe|dat|msg)$'
}

function Start-ShowRunner {
  $start = @{ FilePath = $ExecutablePath; WorkingDirectory = $InstallDirectory }
  if ($RelaunchArguments) { $start.ArgumentList = $RelaunchArguments }
  Start-Process @start
}

function Clear-DirectoryContents([string]$Path) {
  if (Test-Path -LiteralPath $Path -PathType Container) {
    Get-ChildItem -LiteralPath $Path -Force |
      Where-Object { -not (Test-Preserved $_) } |
      Remove-Item -Recurse -Force
  } else {
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
  }
}

function Copy-DirectoryContents([string]$Source, [string]$Destination, [switch]$ExcludeMetadata) {
  New-Item -ItemType Directory -Force -Path $Destination | Out-Null
  $items = Get-ChildItem -LiteralPath $Source -Force |
    Where-Object { -not (Test-Preserved $_) }
  if ($ExcludeMetadata) {
    $items = $items | Where-Object { $_.Name -ne 'manifest.json' }
  }
  $items |
    Copy-Item -Destination $Destination -Recurse -Force
}

function Restore-Backup {
  if (-not (Test-Path -LiteralPath $RollbackDirectory -PathType Container)) {
    throw "ShowRunner rollback backup does not exist: $RollbackDirectory"
  }
  Clear-DirectoryContents $InstallDirectory
  Copy-DirectoryContents $RollbackDirectory $InstallDirectory -ExcludeMetadata
}

function Assert-NoReparseAncestors([string]$Directory) {
  $checked = [IO.Path]::GetFullPath($Directory)
  while ($checked) {
    if (Test-Path -LiteralPath $checked) {
      $item = Get-Item -LiteralPath $checked -Force
      if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Updater directories must not contain junction or symlink ancestors: $checked"
      }
    }
    $parent = Split-Path -Parent $checked
    if ($parent -eq $checked) { break }
    $checked = $parent
  }
}

try {
  Assert-NoReparseAncestors $InstallDirectory
  Assert-NoReparseAncestors $RollbackDirectory
  if (-not (Test-Path -LiteralPath $InstallDirectory -PathType Container)) {
    throw "Install directory does not exist: $InstallDirectory"
  }
  New-Item -ItemType Directory -Force -Path $RollbackDirectory | Out-Null
  $installFullPath = [IO.Path]::GetFullPath($InstallDirectory).TrimEnd('\', '/')
  $rollbackFullPath = [IO.Path]::GetFullPath($RollbackDirectory).TrimEnd('\', '/')
  if ($rollbackFullPath.Equals($installFullPath, [StringComparison]::OrdinalIgnoreCase) -or
      ($rollbackFullPath.StartsWith("$installFullPath\", [StringComparison]::OrdinalIgnoreCase) -and
        -not ($PreserveName -and $rollbackFullPath.StartsWith("$installFullPath\$PreserveName\", [StringComparison]::OrdinalIgnoreCase))) -or
      $installFullPath.StartsWith("$rollbackFullPath\", [StringComparison]::OrdinalIgnoreCase) -or
      $installFullPath -eq [IO.Path]::GetPathRoot($installFullPath).TrimEnd('\', '/') -or
      $rollbackFullPath -eq [IO.Path]::GetPathRoot($rollbackFullPath).TrimEnd('\', '/')) {
    throw "Rollback and install directories must be disjoint and must not be filesystem roots."
  }

  try {
    Wait-Process -Id $ProcessId -Timeout 600
  } catch {
    if (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) {
      throw "ShowRunner did not close before the update timeout."
    }
  }
  if (-not (Test-Path -LiteralPath $PSCommandPath)) { exit 0 }

  if ($Mode -eq "Install") {
    if (-not (Test-Path -LiteralPath $ArchivePath -PathType Leaf)) {
      throw "Update archive does not exist: $ArchivePath"
    }
    New-Item -ItemType Directory -Force -Path $staging | Out-Null
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($ArchivePath, $staging)
    $executableName = [IO.Path]::GetFileName($ExecutablePath)
    $candidate = Get-ChildItem -LiteralPath $staging -Recurse -Filter $executableName -File |
      Select-Object -First 1
    if (-not $candidate) {
      throw "Update archive does not contain $executableName."
    }

    $sourceRoot = Split-Path -Parent $candidate.FullName
    Clear-DirectoryContents $RollbackDirectory
    Copy-DirectoryContents $InstallDirectory $RollbackDirectory
    $metadata = [ordered]@{
      schemaVersion = 1
      createdAtUtc = (Get-Date).ToUniversalTime().ToString("o")
      sourceVersion = $BackupVersion
      executableName = $executableName
    } | ConvertTo-Json
    Set-Content -LiteralPath (Join-Path $RollbackDirectory 'manifest.json') -Value $metadata -Encoding UTF8
    $backupReady = $true

    Clear-DirectoryContents $InstallDirectory
    Copy-DirectoryContents $sourceRoot $InstallDirectory
    if (-not (Test-Path -LiteralPath $ExecutablePath -PathType Leaf)) {
      throw "Updated ShowRunner executable was not installed."
    }
    if ($NewVersion) {
      # Keep the installed-apps entry in step when Inno Setup created it.
      foreach ($hive in 'HKCU:', 'HKLM:') {
        $key = "$hive\Software\Microsoft\Windows\CurrentVersion\Uninstall\{8E4C7D2A-3B51-4F92-9A64-7D1E2F8C5B03}_is1"
        $entry = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if ($entry -and "$($entry.InstallLocation)".TrimEnd('\') -eq $installFullPath) {
          Set-ItemProperty -LiteralPath $key -Name DisplayVersion -Value $NewVersion -ErrorAction SilentlyContinue
          Set-ItemProperty -LiteralPath $key -Name DisplayName -Value "ShowRunner $NewVersion" -ErrorAction SilentlyContinue
        }
      }
    }
  } else {
    if (-not (Test-Path -LiteralPath (Join-Path $RollbackDirectory 'manifest.json') -PathType Leaf)) {
      throw "ShowRunner rollback metadata was not found."
    }
    Restore-Backup
    if (-not (Test-Path -LiteralPath $ExecutablePath -PathType Leaf)) {
      throw "Rolled back ShowRunner executable was not installed."
    }
  }

  Remove-Item -LiteralPath $errorLog -Force -ErrorAction SilentlyContinue
  Start-ShowRunner
} catch {
  $failure = $_.Exception.Message
  if ($Mode -eq "Install" -and $backupReady) {
    try {
      Restore-Backup
    } catch {
      $failure = "$failure The previous version could not be restored: $($_.Exception.Message)"
    }
  }
  # The helper has no window: the next start reports this file to the user.
  Set-Content -LiteralPath $errorLog -Value $failure -Encoding UTF8 -ErrorAction SilentlyContinue
  if (-not (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) -and
      (Test-Path -LiteralPath $ExecutablePath -PathType Leaf)) {
    Start-ShowRunner
  }
  exit 1
} finally {
  if (Test-Path -LiteralPath $staging) {
    Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
  }
  Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
}
''';
