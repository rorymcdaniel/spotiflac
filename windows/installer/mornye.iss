#ifndef AppVersion
  #error AppVersion is required
#endif
#ifndef NumericVersion
  #error NumericVersion is required
#endif
#ifndef BundleDir
  #error BundleDir is required
#endif
#ifndef Arch
  #define Arch "x64"
#endif
#ifndef OutputDir
  #define OutputDir "."
#endif
#ifndef OutputBaseName
  #define OutputBaseName "SpotiFLAC CD-setup"
#endif

#define AppName "SpotiFLAC CD"
#define AppExe "spotiflac.exe"
#define AppUserModelId "com.spotiflac.cd"
#define AppUrl "https://github.com/rorymcdaniel/spotiflac"

#if Arch == "arm64"
  #define AllowedArchitectures "arm64"
#else
  #define AllowedArchitectures "x64compatible"
#endif

[Setup]
AppId={{A4CCBB4D-D941-4BD5-A405-B6D60AC8D428}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=SpotiFLAC CD fork
AppPublisherURL={#AppUrl}
AppSupportURL={#AppUrl}/issues
AppUpdatesURL={#AppUrl}
VersionInfoVersion={#NumericVersion}
VersionInfoProductName={#AppName}
VersionInfoDescription={#AppName} Setup
PrivilegesRequired=lowest
DefaultDirName={userpf}\{#AppName}
DisableDirPage=yes
DisableProgramGroupPage=yes
ChangesAssociations=yes
DefaultGroupName={#AppName}
UsePreviousAppDir=yes
ArchitecturesAllowed={#AllowedArchitectures}
ArchitecturesInstallIn64BitMode={#AllowedArchitectures}
MinVersion=10.0.17763
CloseApplications=no
UninstallLogMode=overwrite
AppMutex=Local\com.spotiflac.cd.instance
RestartApplications=no
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
WizardStyle=modern
Compression=lzma2/fast
LZMAUseSeparateProcess=yes
SolidCompression=yes
OutputDir={#OutputDir}
OutputBaseFilename={#OutputBaseName}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce

[InstallDelete]
Type: files; Name: "{app}\spotiflac_desktop.dll"
; Remove files of the previous version so stale plugins and assets do not
; linger next to the new ones.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; AppUserModelID: "{#AppUserModelId}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; AppUserModelID: "{#AppUserModelId}"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Classes\spotiflac-cd"; ValueType: string; ValueName: ""; ValueData: "URL:{#AppName} Protocol"
Root: HKCU; Subkey: "Software\Classes\spotiflac-cd"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\spotiflac-cd\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"",0"
Root: HKCU; Subkey: "Software\Classes\spotiflac-cd\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#AppExe}"" ""%1"""

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: ShouldRelaunch

[UninstallRun]
; Windows keeps the Jump List of the taskbar button after the program is gone.
Filename: "{app}\{#AppExe}"; Parameters: "--remove-jump-list"; Flags: runhidden skipifdoesntexist; RunOnceId: "RemoveJumpList"

[Code]
function ShouldRelaunch: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:RELAUNCH|0}') = '1');
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Version, Command: String;
begin
  Result := '';
  if GetVersionNumbersString(ExpandConstant('{app}\spotiflac.exe'), Version) and
     (Pos('5.2.7.', Version) = 1) then begin
    if CheckForMutexes('Local\com.spotiflac.app.instance') then begin
      Result := 'Close SpotiFLAC before upgrading.';
      Exit;
    end;
    RegWriteDWordValue(HKCU, 'Software\SpotiFLAC CD', 'From527', 1);
    if RegQueryStringValue(HKCU, 'Software\Classes\spotiflac\shell\open\command', '', Command)
      and (CompareText(Command, ExpandConstant('"{app}\spotiflac.exe" "%1"')) = 0) then
      RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Classes\spotiflac');
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Command: String;
begin
  if CurUninstallStep = usPostUninstall then begin
    if RegQueryStringValue(HKCU, 'Software\Classes\spotiflac-cd\shell\open\command', '', Command)
      and (CompareText(Command, ExpandConstant('"{app}\spotiflac.exe" "%1"')) = 0) then
      RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Classes\spotiflac-cd');
    RegDeleteValue(HKCU, 'Software\SpotiFLAC CD', 'From527');
  end;
end;
