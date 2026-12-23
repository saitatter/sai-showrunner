; Inno Setup 6 installer script for ShowRunner (Windows x64)
; Invoked by scripts/package-flutter-windows.ps1 via ISCC.exe.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef AppNumericVersion
  #define AppNumericVersion "0.0.0.1"
#endif
#ifndef BundleDir
  #error "BundleDir must be defined via /DBundleDir=..."
#endif
#ifndef OutputDir
  #error "OutputDir must be defined via /DOutputDir=..."
#endif
#ifndef RepoRoot
  #error "RepoRoot must be defined via /DRepoRoot=..."
#endif

[Setup]
AppId={{8E4C7D2A-3B51-4F92-9A64-7D1E2F8C5B03}
AppName=ShowRunner
AppVersion={#AppVersion}
AppVerName=ShowRunner {#AppVersion}
VersionInfoVersion={#AppNumericVersion}
AppPublisher=ShowRunner Contributors
AppPublisherURL=https://github.com/saitatter/sai-showrunner
AppSupportURL=https://github.com/saitatter/sai-showrunner/issues
AppUpdatesURL=https://github.com/saitatter/sai-showrunner/releases
DefaultDirName={autopf}\ShowRunner
DefaultGroupName=ShowRunner
AllowNoIcons=yes
LicenseFile={#RepoRoot}\LICENSE.md
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=ShowRunner-Flutter-windows-{#AppVersion}-setup
SetupIconFile={#RepoRoot}\packages\showrunner-flutter\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\showrunner_flutter.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; In-app updates replace the bundle, so files added later are unknown to the
; uninstall log. User data is never stored in these locations.
[UninstallDelete]
Type: filesandordirs; Name: "{app}\data"
Type: files; Name: "{app}\*.dll"

[Icons]
Name: "{group}\ShowRunner"; Filename: "{app}\showrunner_flutter.exe"
Name: "{group}\{cm:UninstallProgram,ShowRunner}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\ShowRunner"; Filename: "{app}\showrunner_flutter.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\showrunner_flutter.exe"; Description: "{cm:LaunchProgram,ShowRunner}"; Flags: nowait postinstall skipifsilent
