; =============================================================================
;  سكربت Inno Setup — إنشاء مُثبّت Windows لبرنامج «صيدليتي»
;  الاستخدام:
;    1) flutter build windows --release
;    2) ثبّت Inno Setup 6 ثم:
;       iscc installer\pharmacy_pos.iss
;  الناتج: installer\output\PharmacyPOS-Setup-<version>.exe
; =============================================================================

#define AppName "صيدليتي"
#define AppNameEn "Pharmacy POS"
#define AppVersion "1.4.1"
#define AppPublisher "صيدليتي"
#define AppExe "pharmacy_pos.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{B7A6C4E2-9F31-4C58-9E7A-3D2B1F8A6C05}
AppName={#AppName} - {#AppNameEn}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={autopf}\PharmacyPOS
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputDir=output
OutputBaseFilename=PharmacyPOS-Setup-{#AppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
SetupIconFile=..\windows\runner\resources\app_icon.ico
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
LicenseFile=..\LICENSE
CloseApplications=yes
RestartApplications=no
VersionInfoVersion={#AppVersion}
VersionInfoProductName={#AppName}
VersionInfoCompany={#AppPublisher}
; لا نحذف بيانات المستخدم عند إلغاء التثبيت (قاعدة البيانات والنسخ الاحتياطية)
UsePreviousAppDir=yes

[Languages]
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "Win7_Compatibility_Kit\*"; DestDir: "{app}\Win7_Compatibility_Kit"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon
; على ويندوز 7 فقط: اختصار لدليل التشغيل بجوار اختصار البرنامج
Name: "{autoprograms}\{#AppName} — دليل ويندوز 7"; Filename: "{app}\Win7_Compatibility_Kit\دليل_تشغيل_ويندوز_7.txt"; Check: IsWindows7

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[Code]
{ ---------------------------------------------------------------------------
  فحص نظام التشغيل قبل التثبيت.

  مهم: محرك Flutter (flutter_windows.dll) يستورد دوال موجودة في Windows 8+
  فقط، وأهمها GetHostNameW من WS2_32.dll. لذلك على Windows 7 لا يفتح البرنامج
  إطلاقًا وتظهر رسالة:
     "Entry Point Not Found — GetHostNameW could not be located in WS2_32.dll"
  الحل الرسمي: Windows 10/11 64-bit، أو تثبيت VxKex على ويندوز 7 (غير مدعوم
  رسميًا لكنه يعمل).
--------------------------------------------------------------------------- }

function IsWindows7(): Boolean;
var
  V: TWindowsVersion;
begin
  GetWindowsVersionEx(V);
  Result := (V.Major = 6) and (V.Minor = 1);
end;

function IsWindows8Family(): Boolean;
var
  V: TWindowsVersion;
begin
  GetWindowsVersionEx(V);
  Result := (V.Major = 6) and ((V.Minor = 2) or (V.Minor = 3));
end;

function InitializeSetup(): Boolean;
var
  V: TWindowsVersion;
begin
  Result := True;
  GetWindowsVersionEx(V);

  { Vista (6.0) أو أقدم: لا أمل في التشغيل حتى مع أدوات التوافق }
  if (V.Major < 6) or ((V.Major = 6) and (V.Minor = 0)) then
  begin
    MsgBox('نظام التشغيل على هذا الجهاز أقدم من Windows 7 ولا يمكن تشغيل البرنامج عليه.' + #13#10#13#10 +
           'الحد الأدنى: Windows 10 أو Windows 11 (64-bit).' + #13#10 +
           'يرجى ترقية الجهاز أولًا.',
           mbCriticalError, MB_OK);
    Result := False;
    Exit;
  end;

  if IsWindows7() then
  begin
    if MsgBox('هذا الجهاز يعمل بنظام Windows 7.' + #13#10#13#10 +
              'البرنامج لن يفتح مباشرة على Windows 7، وستظهر رسالة:' + #13#10 +
              '  "GetHostNameW could not be located in WS2_32.dll"' + #13#10#13#10 +
              'السبب: محرك Flutter يحتاج واجهات موجودة في Windows 8/10 فقط.' + #13#10#13#10 +
              'الخيارات:' + #13#10 +
              '  1) الأفضل: ترقية الجهاز إلى Windows 10/11 (64-bit).' + #13#10 +
              '  2) لويندوز 7 (64-bit) فقط: ثبّت حزمة Visual C++ 2015-2022' + #13#10 +
              '     وبرنامج VxKex ثم فعّله لملف pharmacy_pos.exe.' + #13#10 +
              '     التفاصيل الكاملة ستجدها في مجلد Win7_Compatibility_Kit' + #13#10 +
              '     بعد انتهاء التثبيت.' + #13#10#13#10 +
              'هل تريد متابعة تثبيت البرنامج على أي حال؟',
              mbConfirmation, MB_YESNO) = IDNO then
    begin
      Result := False;
      Exit;
    end;
  end
  else if IsWindows8Family() then
  begin
    MsgBox('هذا الجهاز يعمل بنظام Windows 8/8.1.' + #13#10#13#10 +
           'النظام المدعوم رسميًا هو Windows 10 أو 11 (64-bit).' + #13#10 +
           'قد يعمل البرنامج على 8.1، لكن لو ظهرت أي مشكلة فالحل هو الترقية إلى Windows 10.',
           mbInformation, MB_OK);
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ErrorCode: Integer;
  Guide: String;
begin
  if (CurStep = ssPostInstall) and IsWindows7() then
  begin
    Guide := ExpandConstant('{app}\Win7_Compatibility_Kit\دليل_تشغيل_ويندوز_7.txt');
    MsgBox('تم تثبيت البرنامج، لكنه لن يفتح على Windows 7 قبل تجهيز أدوات التوافق.' + #13#10#13#10 +
           'اتبع الخطوات الموجودة في مجلد Win7_Compatibility_Kit داخل مجلد التثبيت:' + #13#10 +
           '  1) تثبيت Visual C++ 2015-2022 (x64)' + #13#10 +
           '  2) تثبيت تحديث DirectX 11.1 (KB2670838)' + #13#10 +
           '  3) تثبيت VxKex وتفعيله لملف pharmacy_pos.exe' + #13#10#13#10 +
           'سيُفتح الدليل الآن.',
           mbInformation, MB_OK);
    if FileExists(Guide) then
      ShellExec('open', Guide, '', '', SW_SHOWNORMAL, ewNoWait, ErrorCode);
  end;
end;

// ملاحظة: قاعدة البيانات والنسخ الاحتياطية في %APPDATA%\Saidaliti\Saidaliti Pharmacy POS
// ولا تُحذف عند إلغاء التثبيت — احتفظ بها أو انسخها يدويًا قبل إزالة البرنامج.
