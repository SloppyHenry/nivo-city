; Inno-Setup-Skript für den Windows-Installer von Lowlight.
; Bauen (nach tools/release/build_client.sh windows):
;   iscc /DAppVersion=0.1.0 installer\windows\lowlight.iss
#ifndef AppVersion
  #define AppVersion "0.1.1"
#endif

[Setup]
AppId={{6F1C2A8E-4B7D-4E39-9C51-2D8A0E7B3F14}
AppName=Lowlight
AppVersion={#AppVersion}
AppPublisher=Lowlight
DefaultDirName={autopf}\Lowlight
DefaultGroupName=Lowlight
DisableProgramGroupPage=yes
PrivilegesRequiredOverridesAllowed=dialog
OutputDir=..\..\build\dist
OutputBaseFilename=Lowlight-{#AppVersion}-windows-setup
SetupIconFile=..\..\assets\icons\icon.ico
UninstallDisplayIcon={app}\Lowlight.exe
Compression=lzma2/max
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern

[Languages]
Name: "de"; MessagesFile: "compiler:Languages\German.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\build\client\windows\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Lowlight"; Filename: "{app}\Lowlight.exe"
Name: "{autodesktop}\Lowlight"; Filename: "{app}\Lowlight.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Lowlight.exe"; Description: "{cm:LaunchProgram,Lowlight}"; Flags: nowait postinstall skipifsilent
