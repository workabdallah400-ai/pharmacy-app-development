@echo off
chcp 65001 >nul
title تجهيز Windows 7 لتشغيل برنامج صيدليتي
color 0B
setlocal enabledelayedexpansion

echo =====================================================================
echo        تجهيز Windows 7 (64-bit) لتشغيل برنامج صيدليتي
echo =====================================================================
echo.
echo  سبب رسالة الخطأ:
echo    GetHostNameW could not be located in WS2_32.dll
echo  هو أن محرك Flutter يحتاج دوال موجودة في Windows 8/10 فقط.
echo  بدون أداة التوافق VxKex لن يفتح البرنامج على Windows 7.
echo.

rem ---------- 1) فحص معمارية النظام ----------
if "%PROCESSOR_ARCHITECTURE%"=="x86" if "%PROCESSOR_ARCHITEW6432%"=="" (
    color 0C
    echo [خطأ]: نظام التشغيل المثبت 32-bit ^(x86^).
    echo البرنامج مبني 64-bit ولا يعمل على نظام 32-bit إطلاقا.
    echo الحل: تثبيت Windows 10/11 64-bit أو ترقية الجهاز.
    echo.
    pause
    exit /b 1
)
echo [+] معمارية النظام: 64-bit.

rem ---------- 2) فحص إصدار النظام ----------
for /f "tokens=4-5 delims=[.] " %%i in ('ver') do set WINVER=%%i.%%j
echo [+] إصدار النظام: !WINVER!
if not "!WINVER!"=="6.1" (
    echo [i] هذا الجهاز ليس Windows 7 -غالبا Windows 10/11-.
    echo     إن كان البرنامج يعمل فلا حاجة لهذا الملف.
    echo     إن لم يعمل راجع ملف: دليل_التشغيل.txt
    echo.
)

rem ---------- 3) فحص حزمة Visual C++ ----------
set VCOK=1
reg query "HKLM\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64" /v Installed >nul 2>&1 || set VCOK=0
if "!VCOK!"=="0" (
    echo [!] حزمة Visual C++ 2015-2022 غير مثبتة على هذا الجهاز.
) else (
    echo [+] حزمة Visual C++ 2015-2022 مثبتة.
)
echo.

echo =====================================================================
echo                    الخطوات المطلوبة بالترتيب
echo =====================================================================
echo   1. تحديثات Windows Update (وأي Service Pack ناقص).
echo   2. تحديث DirectX 11.1 لويندوز 7 (KB2670838) من Microsoft Update Catalog.
echo   3. حزمة Visual C++ 2015-2022 (x64) - الملف: redist\vc_redist.x64.exe
echo      داخل مجلد تثبيت البرنامج.
echo   4. أداة التوافق VxKex - الملف: KexSetup_Release_1_2_2_2316.exe
echo      بجانب هذا الملف، ثم إعادة تشغيل الجهاز.
echo   5. تفعيل VxKex لملف pharmacy_pos.exe من تبويب VxKex في خصائص الملف.
echo =====================================================================
echo.

if "!VCOK!"=="0" (
    set REDIST=%~dp0..\redist\vc_redist.x64.exe
    if exist "!REDIST!" (
        choice /c 12 /n /m "هل تريد تثبيت حزمة Visual C++ الآن؟ [1] نعم  [2] لا: "
        if errorlevel 2 goto :kex
        echo [*] جارٍ تثبيت حزمة Visual C++...
        "!REDIST!" /install /quiet /norestart
        echo [i] إن ظهرت رسالة صلاحيات المدير فاضغط نعم، ثم أعد تشغيل الجهاز.
        echo.
    )
)

:kex
if exist "%~dp0KexSetup_Release_1_2_2_2316.exe" (
    choice /c 12 /n /m "هل تريد تثبيت أداة التوافق VxKex الآن؟ [1] نعم  [2] لا: "
    if errorlevel 2 goto :end
    echo [*] جارٍ تشغيل مثبت VxKex...
    start "" "%~dp0KexSetup_Release_1_2_2_2316.exe"
    echo.
    echo [+] أكمل خطوات التثبيت ثم أعد تشغيل الجهاز.
    echo.
)

:end
echo =====================================================================
echo                    تفعيل VxKex للبرنامج
echo =====================================================================
echo   1. اضغط بزر الفأرة الأيمن على الملف:
echo        %%LOCALAPPDATA%%\Programs\PharmacyPOS\pharmacy_pos.exe
echo      ثم اختر: Properties  -خصائص-.
echo   2. افتح تبويب: VxKex
echo      -أو شغّل KexConfig من قائمة ابدأ-.
echo   3. فعّل: [Enable VxKex for this program] واختر: Windows 10.
echo   4. اضغط OK ثم شغّل البرنامج من اختصار صيدليتي.
echo.
echo للتفاصيل الكاملة افتح الملف: دليل_تشغيل_ويندوز_7.txt
echo.
pause
