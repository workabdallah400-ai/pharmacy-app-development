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
#define AppVersion "1.3.0"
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

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[Code]
function InitializeSetup(): Boolean;
var
  Version: TWindowsVersion;
begin
  GetWindowsVersionEx(Version);
  if (Version.Major = 6) and (Version.Minor = 1) then
  begin
    MsgBox('ملاحظة هامة لنظام Windows 7:' + #13#10#13#10 +
           'تم اكتشاف نظام Windows 7 على هذا الجهاز.' + #13#10 +
           'لتشغيل البرنامج بنجاح، يرجى التأكد من تثبيت حزمة Visual C++ 2015-2022 وتحديث DirectX 11.1.' + #13#10 +
           'ستجد أدوات التوافق مدمجة في مجلد Win7_Compatibility_Kit بعد اكتمال التثبيت.', mbInformation, MB_OK);
  end;
  Result := True;
end;

// ملاحظة: قاعدة البيانات والنسخ الاحتياطية في %APPDATA%\Saidaliti\Saidaliti Pharmacy POS
// ولا تُحذف عند إلغاء التثبيت — احتفظ بها أو انسخها يدويًا قبل إزالة البرنامج.
