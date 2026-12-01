; Instalador EXE do NÓ.
; O payload é preparado pelo CI (NO.exe + DLLs + data) e passado em /DPayloadDir.
#define MyAppName "NÓ - suporte remoto local"
#ifndef MyAppVersion
  #define MyAppVersion "1.5.2"
#endif
#ifndef MyAppBuild
  #define MyAppBuild "69"
#endif
#define MyAppPublisher "Purslane Tech Pte. Ltd."
#define MyAppExeName "NO.exe"
#ifndef PayloadDir
  #define PayloadDir "payload"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\installer-output"
#endif

[Setup]
AppId={{B6E0F3D4-2A7C-4F1E-9A3B-8C5D7E2F1A90}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\NO
DefaultGroupName=NÓ
DisableProgramGroupPage=yes
DisableDirPage=yes
DisableWelcomePage=yes
DisableReadyPage=yes
DisableFinishedPage=yes
PrivilegesRequired=admin
OutputDir={#OutputDir}
OutputBaseFilename=Instalar-NO
SetupIconFile=..\icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
MinVersion=10.0
CloseApplications=yes
RestartApplications=no
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription=Instalador do NÓ
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoVersion={#MyAppVersion}.{#MyAppBuild}
VersionInfoOriginalFileName=Instalar-NO.exe

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Messages]
brazilianportuguese.WelcomeLabel1=Bem-vindo ao assistente de instalação do NÓ
brazilianportuguese.WelcomeLabel2=Este software é de uso pessoal, sem custo e sem mensalidade. Ele apenas facilita o uso do acesso remoto sem custo.

[Tasks]
Name: "vpn_tailscale"; Description: "Instalar Tailscale (VPN para acesso remoto)"; Flags: unchecked
Name: "vpn_radmin"; Description: "Instalar Radmin VPN (alternativa para acesso remoto)"; Flags: unchecked

; Remove resquícios do instalador PowerShell anterior, que criava atalhos e
; scripts auxiliares com nomes diferentes.
[InstallDelete]
Type: files; Name: "{commondesktop}\NO.lnk"
Type: files; Name: "{commonprograms}\NO.lnk"
Type: filesandordirs; Name: "{commonappdata}\NO"

[Registry]
Root: HKLM; Subkey: "Software\Microsoft\Windows\CurrentVersion\Uninstall\NO"; Flags: deletekey
Root: HKLM32; Subkey: "Software\Microsoft\Windows\CurrentVersion\Uninstall\NO"; Flags: deletekey

[Files]
Source: "{#PayloadDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "vpn-setup.ps1"; DestDir: "{tmp}"; Flags: deleteafterinstall

[Icons]
Name: "{autoprograms}\NÓ"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"
Name: "{autodesktop}\NÓ"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"

[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{tmp}\vpn-setup.ps1"" -Vendor Tailscale -StatusFile ""{tmp}\vpn-tailscale.status"""; StatusMsg: "Instalando Tailscale..."; Flags: runhidden waituntilterminated; Tasks: vpn_tailscale
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{tmp}\vpn-setup.ps1"" -Vendor Radmin -StatusFile ""{tmp}\vpn-radmin.status"""; StatusMsg: "Instalando Radmin VPN..."; Flags: runhidden waituntilterminated; Tasks: vpn_radmin
Filename: "{app}\{#MyAppExeName}"; Flags: nowait runasoriginaluser skipifsilent

[UninstallRun]
Filename: "{sys}\sc.exe"; Parameters: "stop NO"; WorkingDir: "{tmp}"; Flags: runhidden waituntilterminated; RunOnceId: "StopNOService"
Filename: "{sys}\taskkill.exe"; Parameters: "/F /IM NO.exe"; WorkingDir: "{tmp}"; Flags: runhidden waituntilterminated; RunOnceId: "StopNOProcess"
Filename: "{app}\{#MyAppExeName}"; Parameters: "--uninstall-service"; WorkingDir: "{tmp}"; Flags: runhidden waituntilterminated; RunOnceId: "RemoveNOService"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""NO 21118 TCP"""; WorkingDir: "{tmp}"; Flags: runhidden waituntilterminated; RunOnceId: "RemoveNOFirewallTCP"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""NO 21118 UDP"""; WorkingDir: "{tmp}"; Flags: runhidden waituntilterminated; RunOnceId: "RemoveNOFirewallUDP"

[Code]
var
  InstallLog: string;

procedure AddLog(const S: string);
begin
  Log(S);
  if InstallLog <> '' then
    SaveStringToFile(InstallLog, GetDateTimeString('yyyy-mm-dd hh:nn:ss', '-', ':') + ' ' + S + #13#10, True);
end;

function RunHidden(const FileName, Params, WorkingDir: string): Integer;
var
  ResultCode: Integer;
begin
  Result := -1;
  if Exec(FileName, Params, WorkingDir, SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    Result := ResultCode
  else
    AddLog('Falha ao executar: ' + FileName + ' ' + Params);
end;

function VpnStatusFailed(const StatusFile: string): Boolean;
var
  Status: AnsiString;
begin
  Result := False;
  if FileExists(StatusFile) and LoadStringFromFile(StatusFile, Status) then
    Result := Trim(Status) <> 'OK';
end;

function InitializeSetup(): Boolean;
begin
  InstallLog := GetEnv('TEMP');
  if InstallLog = '' then
    InstallLog := ExpandConstant('{tmp}');
  InstallLog := InstallLog + '\NO-install.log';
  AddLog('Iniciando instalador do NÓ.');
  Result := True;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  R: Integer;
  Exe: string;
  Msg: string;
begin
  if CurStep = ssInstall then
  begin
    AddLog('Parando instância e serviço existentes.');
    RunHidden(ExpandConstant('{sys}\sc.exe'), 'stop NO', ExpandConstant('{tmp}'));
    RunHidden(ExpandConstant('{sys}\ping.exe'), '-n 2 127.0.0.1', ExpandConstant('{tmp}'));
    RunHidden(ExpandConstant('{sys}\taskkill.exe'), '/F /IM NO.exe', ExpandConstant('{tmp}'));
    RunHidden(ExpandConstant('{sys}\ping.exe'), '-n 2 127.0.0.1', ExpandConstant('{tmp}'));
  end
  else if CurStep = ssPostInstall then
  begin
    if WizardIsTaskSelected('vpn_tailscale') then
      SaveStringToFile(ExpandConstant('{tmp}\vpn-tailscale.status'), 'FAILED', False);
    if WizardIsTaskSelected('vpn_radmin') then
      SaveStringToFile(ExpandConstant('{tmp}\vpn-radmin.status'), 'FAILED', False);

    AddLog('Criando regras de firewall.');
    R := RunHidden(ExpandConstant('{sys}\netsh.exe'), 'advfirewall firewall delete rule name="NO 21118 TCP"', '');
    R := RunHidden(ExpandConstant('{sys}\netsh.exe'), 'advfirewall firewall add rule name="NO 21118 TCP" dir=in action=allow protocol=TCP localport=21118 profile=any', '');
    if R <> 0 then
      AddLog('Aviso: firewall TCP retornou ' + IntToStr(R));
    R := RunHidden(ExpandConstant('{sys}\netsh.exe'), 'advfirewall firewall delete rule name="NO 21118 UDP"', '');
    R := RunHidden(ExpandConstant('{sys}\netsh.exe'), 'advfirewall firewall add rule name="NO 21118 UDP" dir=in action=allow protocol=UDP localport=21118 profile=any', '');
    if R <> 0 then
      AddLog('Aviso: firewall UDP retornou ' + IntToStr(R));

    Exe := ExpandConstant('{app}\NO.exe');
    AddLog('Instalando serviço do NÓ.');
    R := RunHidden(Exe, '--install-service', ExpandConstant('{tmp}'));
    if R <> 0 then
    begin
      AddLog('Falha ao instalar serviço. Código: ' + IntToStr(R));
      MsgBox('Não foi possível instalar o serviço do NÓ (código ' + IntToStr(R) + ').' + #13#10 + #13#10 + 'Log: ' + InstallLog, mbError, MB_OK);
      Abort;
    end;

    R := RunHidden(ExpandConstant('{sys}\sc.exe'), 'start NO', '');
    if R <> 0 then
    begin
      R := RunHidden(ExpandConstant('{sys}\sc.exe'), 'query NO', '');
      if R <> 0 then
      begin
        AddLog('Serviço não encontrado após instalação.');
        MsgBox('O serviço do NÓ não foi encontrado após a instalação.' + #13#10 + #13#10 + 'Log: ' + InstallLog, mbError, MB_OK);
        Abort;
      end;
    end;
    AddLog('Instalação concluída.');
  end
  else if CurStep = ssDone then
  begin
    if not WizardSilent then
    begin
      Msg := '';
      if VpnStatusFailed(ExpandConstant('{tmp}\vpn-tailscale.status')) then
        Msg := 'Tailscale não foi instalado.';
      if VpnStatusFailed(ExpandConstant('{tmp}\vpn-radmin.status')) then
      begin
        if Msg <> '' then
          Msg := Msg + #13#10;
        Msg := Msg + 'Radmin VPN não foi instalado.';
      end;
      if Msg <> '' then
      begin
        AddLog('Falha na instalação de VPN: ' + Msg);
        MsgBox(Msg + #13#10 + #13#10 +
          'O NÓ foi instalado normalmente. Consulte %TEMP%\NO-vpn-install.log para o motivo.', mbInformation, MB_OK);
      end;
    end;
  end;
end;
