; =============================================================================
;  سكربت Inno Setup — مُثبّت «صيدليتي» الكامل (ملف واحد يثبت كل شيء)
;
;  يحتوي هذا المُثبّت على:
;    - ملفات البرنامج
;    - حزمة Visual C++ 2015-2022 (تُثبَّت تلقائيًا عند الحاجة)
;    - طبقة توافق Windows 7 مدمجة داخل البرنامج (ملفات KEX*.dll) — تعمل مباشرة
;    - أدوات وأدلة Windows 7 + VxKex كحل احتياطي اختياري (بدون إنترنت)
;    - دليل التشغيل للعميل + اختصارات
;
;  الاستخدام:
;    1) flutter build windows --release
;    2) python installer\win7shim\patch_imports.py   (توافق ويندوز 7)
;    3) ضع vc_redist.x64.exe و KexSetup في installer\redist\
;    4) iscc installer\pharmacy_pos.iss
; =============================================================================

#define AppName "صيدليتي"
#define AppNameEn "Pharmacy POS"
#define AppVersion "1.4.11"
#define AppPublisher "صيدليتي"
#define AppExe "pharmacy_pos.exe"
#define BuildDir "..\build\windows\x64\runner\Release"
#define RedistDir "redist"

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
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
; ---- البرنامج ----
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

; ---- حزمة Visual C++ (تُثبَّت تلقائيًا عند الحاجة، وتبقى للتشغيل اليدوي) ----
Source: "{#RedistDir}\vc_redist.x64.exe"; DestDir: "{app}\redist"; Flags: ignoreversion

; ---- أدوات وأدلة التشغيل ----
Source: "Win7_Compatibility_Kit\*"; DestDir: "{app}\Win7_Compatibility_Kit"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "دليل_التشغيل.txt"; DestDir: "{app}"; Flags: ignoreversion

; ---- مُثبّت VxKex (لويندوز 7 فقط، اختياري) ----
Source: "{#RedistDir}\KexSetup_Release_1_2_2_2316.exe"; DestDir: "{app}\Win7_Compatibility_Kit"; Flags: ignoreversion; Check: IsWindows7

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autoprograms}\{#AppName} — دليل التشغيل"; Filename: "{app}\دليل_التشغيل.txt"
Name: "{autoprograms}\{#AppName} — دليل ويندوز 7"; Filename: "{app}\Win7_Compatibility_Kit\دليل_تشغيل_ويندوز_7.txt"; Check: IsWindows7
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[Code]
{ ---------------------------------------------------------------------------
  ملاحظات فنية:
  - محرك Flutter (flutter_windows.dll) يستورد GetHostNameW وPathCchCombineEx
    وWaitOnAddress وغيرها، وهي دوال غير موجودة في Windows 7. لذلك تبني
    أداة الإصدار خمس مكتبات صغيرة (KEX*.dll) وتُعيد ربط المحرك بها
    (installer\win7shim). النتيجة: البرنامج يعمل على ويندوز 7 مباشرة
    دون أي أداة خارجية، وعلى ويندوز 10/11 تُمرَّر الاستدعاءات إلى النظام
    الأصلي فلا يتغير السلوك.
  - حزمة VC++ تُثبَّت تلقائيًا فقط لو غير موجودة، عبر RegQueryDWordValue على
    مفتاح Runtimes\x64 (تتطلب صلاحيات مدير — يظهر طلب UAC عند الحاجة).
--------------------------------------------------------------------------- }

var
  VCPage: TOutputProgressWizardPage;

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

function VCRedistInstalled(): Boolean;
var
  Installed: Cardinal;
begin
  Result := RegQueryDWordValue(HKLM64,
    'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64',
    'Installed', Installed) and (Installed = 1);
end;

function ShouldInstallVC(): Boolean;
begin
  // /FORCEVC لاختبار المسار حتى لو الحزمة مثبتة (للمطوّر فقط)
  Result := (not VCRedistInstalled()) or
    (Pos('/FORCEVC', UpperCase(GetCmdTail)) > 0);
end;

procedure InitializeWizard();
begin
  VCPage := CreateOutputProgressPage(
    'تجهيز متطلبات التشغيل',
    'جارٍ تثبيت حزمة Microsoft Visual C++ 2015-2022 (x64). قد يستغرق هذا دقيقة...');
end;

procedure InstallVCRedist();
var
  ResultCode: Integer;
  Redist: String;
  Shown: Boolean;
begin
  Redist := ExpandConstant('{app}\redist\vc_redist.x64.exe');
  if not FileExists(Redist) then
    Exit;

  Shown := False;
  try
    if not WizardSilent() then
    begin
      VCPage.SetText('جارٍ تثبيت Microsoft Visual C++ 2015-2022 (x64)...',
        'يُرجى الانتظار، قد يستغرق هذا دقيقة.');
      VCPage.SetProgress(0, 100);
      VCPage.Show();
      Shown := True;
    end;

    if Exec(Redist, '/install /quiet /norestart', '', SW_HIDE,
            ewWaitUntilTerminated, ResultCode) then
    begin
      // 0 = نجاح، 1638 = نسخة أحدث مثبتة، 3010 = يحتاج إعادة تشغيل
      if (ResultCode = 3010) then
        MsgBox('تم تثبيت حزمة Visual C++ بنجاح.' + #13#10#13#10 +
               'مطلوب إعادة تشغيل الجهاز قبل تشغيل البرنامج.', mbInformation, MB_OK)
      else if (ResultCode = 5) or (ResultCode = 1223) then
        MsgBox('تحتاج حزمة Visual C++ إلى صلاحيات المدير.' + #13#10#13#10 +
               'أغلق هذه النافذة، ثم شغّل ملف التثبيت بالزر الأيمن ←' + #13#10 +
               '«تشغيل كمسؤول» (Run as administrator).' + #13#10#13#10 +
               'أو شغّل الملف التالي يدويًا ثم أعد تشغيل الجهاز:' + #13#10 + Redist,
               mbInformation, MB_OK)
      else if (ResultCode <> 0) and (ResultCode <> 1638) then
        MsgBox('تنبيه: لم تكتمل حزمة Visual C++ النظامية (رمز ' + IntToStr(ResultCode) + ').' + #13#10#13#10 +
               'ملاحظة: ملفات ومكتبات التشغيل مدمجة بالفعل داخل مجلد البرنامج وسيعمل مباشرة دون مشاكل.',
               mbInformation, MB_OK);
    end
    else
    begin
      MsgBox('تعذّر تشغيل حزمة Visual C++ تلقائيًا (قد يكون طلب صلاحيات المدير مرفوضًا).' + #13#10#13#10 +
             'شغّل الملف التالي يدويًا ثم أعد فتح البرنامج:' + #13#10 + Redist,
             mbInformation, MB_OK);
    end;
  finally
    if Shown then
      VCPage.Hide();
  end;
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

  if IsWindows7() and not WizardSilent() then
  begin
    if MsgBox('هذا الجهاز يعمل بنظام Windows 7.' + #13#10#13#10 +
              'البرنامج يعمل على Windows 7 مباشرة: النسخة تحتوي على طبقة' + #13#10 +
              'توافق مدمجة تُكمل دوال النظام الناقصة، فلا تحتاج تثبيت أي' + #13#10 +
              'برنامج إضافي.' + #13#10#13#10 +
              'المُثبّت سيكمل الآن، وسيثبّت حزمة Visual C++ تلقائيًا إن كانت' + #13#10 +
              'ناقصة. لو ظهرت أي مشكلة عند التشغيل (رسالة عن ملف ناقص أو' + #13#10 +
              'GetHostNameW) فمجلد Win7_Compatibility_Kit يحتوي حلاً بديلاً' + #13#10 +
              'جاهزًا (VxKex) بدون إنترنت.' + #13#10#13#10 +
              'ملاحظة: يلزم Windows 7 نسخة 64-bit.' + #13#10#13#10 +
              'هل تريد متابعة التثبيت؟',
              mbConfirmation, MB_YESNO) = IDNO then
    begin
      Result := False;
      Exit;
    end;
  end
  else if IsWindows8Family() and not WizardSilent() then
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
  if CurStep <> ssPostInstall then
    Exit;

  // 1) حزمة Visual C++ (تلقائيًا عند الحاجة)
  if ShouldInstallVC() then
    InstallVCRedist();

  // 2) على ويندوز 7: تنبيه مختصر وفتح الدليل (لا يظهر في التحديث الصامت)
  if IsWindows7() and not WizardSilent() then
  begin
    Guide := ExpandConstant('{app}\Win7_Compatibility_Kit\دليل_تشغيل_ويندوز_7.txt');
    MsgBox('تم التثبيت بنجاح.' + #13#10#13#10 +
           'البرنامج يعمل على Windows 7 مباشرة بفضل طبقة التوافق المدمجة؛' + #13#10 +
           'شغّله من اختصار «صيدليتي» على سطح المكتب.' + #13#10#13#10 +
           'إن ظهرت أي مشكلة فافحص أولًا:' + #13#10 +
           '  • وجود ملفات KEX*.dll بجانب pharmacy_pos.exe' + #13#10 +
           '  • تثبيت حزمة Visual C++ (مجلد redist)' + #13#10 +
           '  • تحديث KB2670838 (DirectX 11.1)' + #13#10#13#10 +
           'سيُفتح الدليل الآن بالتفصيل، وفيه أيضًا حل احتياطي اختياري (VxKex).',
           mbInformation, MB_OK);
    if FileExists(Guide) then
      ShellExec('open', Guide, '', '', SW_SHOWNORMAL, ewNoWait, ErrorCode);
  end;
end;

// ملاحظة: قاعدة البيانات والنسخ الاحتياطية في %APPDATA%\Saidaliti\Saidaliti Pharmacy POS
// ولا تُحذف عند إلغاء التثبيت — احتفظ بها أو انسخها يدويًا قبل إزالة البرنامج.
