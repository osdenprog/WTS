; WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
; Noncommercial license with attribution - see LICENSE and NOTICE.
;
; Inno Setup 6 script. Compile with:  "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\Inno\WTS.iss
; Output: installer\Inno\dist\WTS-Setup-1.0.0.exe
;
; Per-user install (no admin rights needed). Appears in Windows Settings > Apps and in the classic
; Control Panel "Programs and Features" with an Uninstall button.

#define MyAppName "WTS"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "OSden GK init"
#define MyAppURL "https://github.com/osdenprog/WTS"
#define FragmentGuid "{7d3a6b52-9c1e-4f0a-8e55-2b6f1c0d4a7e}"

[Setup]
AppId={{7D3A6B52-9C1E-4F0A-8E55-2B6F1C0D4A7E}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
AppCopyright=Copyright (c) 2026 {#MyAppPublisher}
VersionInfoVersion={#MyAppVersion}
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} Setup
DefaultDirName={localappdata}\Programs\{#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
LicenseFile=..\..\LICENSE
InfoAfterFile=after-install.txt
OutputDir=dist
OutputBaseFilename=WTS-Setup-{#MyAppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayName={#MyAppName}
CloseApplications=no
ChangesEnvironment=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "wtprofile"; Description: "Add the Windows Terminal profile ""PowerShell + WTS"" (hide or show it in Windows Terminal Settings to turn WTS off or on)"; GroupDescription: "Windows Terminal integration:"

[Files]
Source: "..\..\src\WTS\*"; DestDir: "{app}\WTS"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\NOTICE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\COMMERCIAL-LICENSE.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\docs\MANUAL.md"; DestDir: "{app}\docs"; Flags: ignoreversion
Source: "..\..\docs\ARCHITECTURE.md"; DestDir: "{app}\docs"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}\Uninstall {#MyAppName}"; Filename: "{uninstallexe}"

[Registry]
Root: HKCU; Subkey: "Software\{#MyAppName}"; ValueType: string; ValueName: "InstallDir"; ValueData: "{app}"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\{#MyAppName}"; ValueType: string; ValueName: "Version"; ValueData: "{#MyAppVersion}"

[Run]
Filename: "wt.exe"; Description: "Open Windows Terminal"; Flags: nowait postinstall skipifsilent shellexec unchecked

[UninstallDelete]
Type: filesandordirs; Name: "{localappdata}\Microsoft\Windows Terminal\Fragments\{#MyAppName}"

[Code]
function FragmentDir: String;
begin
  Result := ExpandConstant('{localappdata}\Microsoft\Windows Terminal\Fragments\{#MyAppName}');
end;

function JsonEscape(const S: String): String;
begin
  Result := S;
  StringChangeEx(Result, '\', '\\', True);
  StringChangeEx(Result, '"', '\"', True);
end;

procedure WriteFragment;
var
  Shell, Psd1, Cmd: String;
  Lines: TArrayOfString;
begin
  if FileSearch('pwsh.exe', GetEnv('PATH')) <> '' then
    Shell := 'pwsh.exe'
  else
    Shell := 'powershell.exe';
  Psd1 := ExpandConstant('{app}\{#MyAppName}\{#MyAppName}.psd1');
  StringChangeEx(Psd1, '''', '''''', True);   { escape ' for PowerShell }
  Cmd := Shell + ' -NoLogo -NoExit -ExecutionPolicy Bypass -Command "Import-Module ''' + Psd1 + '''; Enable-WTS"';

  SetArrayLength(Lines, 14);
  Lines[0]  := '{';
  Lines[1]  := '  "profiles": [';
  Lines[2]  := '    {';
  Lines[3]  := '      "name": "PowerShell + WTS",';
  Lines[4]  := '      "guid": "{#FragmentGuid}",';
  Lines[5]  := '      "commandline": "' + JsonEscape(Cmd) + '",';
  Lines[6]  := '      "startingDirectory": "%USERPROFILE%",';
  Lines[7]  := '      "icon": "ms-appx:///ProfileIcons/{574e775e-4f2a-5b96-ac1e-a2962a402336}.png",';
  Lines[8]  := '      "hidden": false';
  Lines[9]  := '    }';
  Lines[10] := '  ]';
  Lines[11] := '}';
  Lines[12] := '';
  Lines[13] := '';
  ForceDirectories(FragmentDir);
  SaveStringsToUTF8File(FragmentDir + '\wts.json', Lines, False);
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    if WizardIsTaskSelected('wtprofile') then
      WriteFragment
    else
      DelTree(FragmentDir, True, True, True);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  SettingsDir: String;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    SettingsDir := ExpandConstant('{userappdata}\{#MyAppName}');
    if DirExists(SettingsDir) and (not UninstallSilent) then
      if MsgBox('Also delete your WTS settings (' + SettingsDir + ')?', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        DelTree(SettingsDir, True, True, True);
  end;
end;
