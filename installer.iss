; The Windows installer. build.ps1 runs this once the program is in dist\, and passes the version.
; It installs for one user and never asks for an administrator, because Blood Bank replaces its own
; files when it updates.
#ifndef Version
  #error Run build.ps1, which passes the version
#endif

[Setup]
; Never change this: it's how Windows knows a newer installer is the same program. renew.blood has it too.
AppId=gcole14.BloodBank
AppName=Blood Bank
AppVersion={#Version}
AppVerName=Blood Bank
AppPublisher=gcole14
AppPublisherURL=https://github.com/gcole14/blood-bank
AppSupportURL=https://github.com/gcole14/blood-bank/issues
AppUpdatesURL=https://github.com/gcole14/blood-bank/releases
VersionInfoVersion={#Version}
PrivilegesRequired=lowest
DefaultDirName={autopf}\Blood Bank
DisableDirPage=yes
DisableProgramGroupPage=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
WizardStyle=modern
SetupIconFile=target\icon.ico
UninstallDisplayIcon={app}\Blood Bank.exe
OutputDir=dist
OutputBaseFilename=blood-bank-{#Version}-windows-x64-setup
SolidCompression=yes

[Files]
Source: "dist\Blood Bank\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Blood Bank"; Filename: "{app}\Blood Bank.exe"; WorkingDir: "{app}"

[Run]
Filename: "{app}\Blood Bank.exe"; Description: "Open Blood Bank"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; What its own updates may have added. The library, in %LOCALAPPDATA%\Blood Bank, stays.
Type: filesandordirs; Name: "{app}\fonts"
Type: filesandordirs; Name: "{app}\.update"

[Code]
// Windows won't delete a program that's running, and closing it here could end a build half way.
function IsOpen: Boolean;
var
  Exe: String;
  Held: TFileStream;
begin
  Result := False;
  Exe := ExpandConstant('{app}\Blood Bank.exe');
  if not FileExists(Exe) then exit;
  try
    Held := TFileStream.Create(Exe, fmOpenReadWrite or fmShareExclusive);
    Held.Free;
  except
    Result := True;
  end;
end;

function InitializeUninstall: Boolean;
begin
  Result := True;
  while Result and IsOpen do
    Result := SuppressibleMsgBox('Blood Bank is open. Close it, then choose Retry.', mbError, MB_RETRYCANCEL, IDCANCEL) = IDRETRY;
end;
