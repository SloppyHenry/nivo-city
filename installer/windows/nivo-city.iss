; Inno-Setup-Skript für den Windows-Installer von Nivo City.
; Bauen (nach tools/release/build_client.sh windows):
;   iscc /DAppVersion=0.1.0 installer\windows\nivo-city.iss
#ifndef AppVersion
  #define AppVersion "0.6.1.1"
#endif

[Setup]
AppId={{6F1C2A8E-4B7D-4E39-9C51-2D8A0E7B3F14}
AppName=Nivo City
AppVersion={#AppVersion}
AppPublisher=Nivo City
DefaultDirName={autopf}\Nivo City
DefaultGroupName=Nivo City
DisableProgramGroupPage=yes
PrivilegesRequiredOverridesAllowed=dialog
OutputDir=..\..\build\dist
OutputBaseFilename=NivoCity-{#AppVersion}-windows-setup
SetupIconFile=..\..\assets\icons\icon.ico
UninstallDisplayIcon={app}\NivoCity.exe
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
Name: "{autoprograms}\Nivo City"; Filename: "{app}\NivoCity.exe"
Name: "{autodesktop}\Nivo City"; Filename: "{app}\NivoCity.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\NivoCity.exe"; Description: "{cm:LaunchProgram,Nivo City}"; Flags: nowait postinstall skipifsilent
