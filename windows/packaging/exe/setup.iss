; Inno Setup script for 宏曦影视 (Windows)
; Build with: ISCC.exe /DAppVersion=1.0.0 /DSourceDir=build\windows\x64\runner\Release /DOutputDir=dist setup.iss

#ifndef AppVersion
#define AppVersion "1.0.0"
#endif

#ifndef SourceDir
#define SourceDir "build\windows\x64\runner\Release"
#endif

#ifndef OutputDir
#define OutputDir "dist"
#endif

#define AppName "宏曦影视"
#define AppExeName "idsfun.exe"
#define AppPublisher "Hongxi"
#define AppURL "https://github.com/1462316579/maccms10-app"
#define AppId "{6D1B8D6A-4F2A-4D6A-9C9D-2026HONGXIAPP}"

[Setup]
AppId={#AppId}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}
AppUpdatesURL={#AppURL}
DefaultDirName={autopf}\HongxiYingshi
DefaultGroupName={#AppName}
; Allow user to choose install path
DisableDirPage=no
; Allow user to choose start menu folder
DisableProgramGroupPage=no
OutputDir={#OutputDir}
OutputBaseFilename=hongxi-yingshi-{#AppVersion}-windows-x64-setup
SetupIconFile=..\..\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式(&D)"; GroupDescription: "附加快捷方式:"; Flags: unchecked
Name: "startmenuicon"; Description: "创建开始菜单快捷方式(&S)"; GroupDescription: "附加快捷方式:";

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: startmenuicon
Name: "{autoprograms}\{#AppName}\卸载 {#AppName}"; Filename: "{uninstallexe}"; Tasks: startmenuicon
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "启动 {#AppName}(&L)"; Flags: nowait postinstall skipifsilent
