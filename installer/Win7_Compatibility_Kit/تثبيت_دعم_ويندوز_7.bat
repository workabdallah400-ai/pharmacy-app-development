@echo off
chcp 65001 >nul
title تجهيز Windows 7 لتشغيل برنامج صيدليتي
color 0B

echo =====================================================================
echo        تجهيز Windows 7 (64-bit) لتشغيل برنامج صيدليتي
echo =====================================================================
echo.
echo  سبب رسالة الخطأ:
echo    GetHostNameW could not be located in WS2_32.dll
echo  هو أن محرك Flutter يحتاج دوال موجودة في Windows 8/10 فقط.
echo  بدون أداة التوافق VxKex لن يفتح البرنامج على Windows 7.
echo.

:: 1. فحص معمارية النظام (32 أم 64)
if "%PROCESSOR_ARCHITECTURE%"=="x86" if "%PROCESSOR_ARCHITEW6432%"=="" (
    color 0C
    echo [خطأ]: نظام التشغيل المثبّت 32-bit (x86).
    echo البرنامج مبني 64-bit ولا يعمل على نظام 32-bit إطلاقًا.
    echo الحل: تثبيت Windows 10/11 64-bit أو ترقية الجهاز.
    echo.
    pause
    exit /b 1
)

echo [+] معمارية النظام: 64-bit.
echo.

:: 2. فحص إصدار الويندوز
for /f "tokens=4-5 delims=[.] " %%i in ('ver') do set WINVER=%%i.%%j
echo [+] إصدار الويندوز: %WINVER%

if "%WINVER%"=="6.1" (
    echo [+] تم التعرف على Windows 7. ستحتاج VxKex كما هو موضح بالأسفل.
) else (
    echo [i] الجهاز ليس Windows 7 ^(غالبًا Windows 10/11^).
    echo     إن لم يكن البرنامج يعمل، راجع دليل التشغيل المرفق.
)

echo.
echo =====================================================================
echo              الأدوات المطلوبة بالترتيب على Windows 7:
echo =====================================================================
echo 1. حزمة Service Pack 1 (إن لم تكن مثبتة).
echo 2. Visual C++ 2015-2022 Redistributable (x64).
echo 3. تحديث DirectX 11.1 لويندوز 7 (KB2670838).
echo 4. برنامج VxKex ثم تفعيله لملف pharmacy_pos.exe.
echo =====================================================================
echo.

choice /c 12 /n /m "اضغط [1] لفتح صفحات التحميل الثلاثة، أو [2] للخروج: "
if errorlevel 2 goto :end
if errorlevel 1 goto :downloads

:downloads
echo.
echo [*] جارٍ فتح صفحات التحميل في المتصفح...
start https://aka.ms/vs/17/release/vc_redist.x64.exe
start https://www.catalog.update.microsoft.com/Search.aspx?q=KB2670838
start https://github.com/vxiiduu/VxKex/releases/latest
echo.
echo [+] بعد تثبيت الأدوات الثلاثة:
echo     - افتح مجلد تثبيت البرنامج من قائمة ابدأ ^(صيدليتي^).
echo     - اضغط بزر الفأرة الأيمن على pharmacy_pos.exe ثم Properties.
echo     - تبويب VxKex ثم فعّل [Enable VxKex for this program] واختر Windows 10.
echo     - شغّل البرنامج من الاختصار.
echo.

:end
echo.
echo للتفاصيل الكاملة افتح ملف: دليل_تشغيل_ويندوز_7.txt
echo.
pause
