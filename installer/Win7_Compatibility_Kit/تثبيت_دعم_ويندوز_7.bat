@echo off
chcp 65001 >nul
title أداة تجهيز ويندوز 7 لتشغيل برنامج صيدليتي
color 0B

echo =====================================================================
echo           أداة فحص وتجهيز نظام Windows 7 لتشغيل برنامج صيدليتي
echo =====================================================================
echo.

:: 1. فحص معمارية النظام (32 بت أم 64 بت)
if "%PROCESSOR_ARCHITECTURE%"=="x86" if "%PROCESSOR_ARCHITEW6432"=="" (
    color 0C
    echo [خطأ جسيم]: نظام التشغيل المثبت هو 32-bit (x86).
    echo برنامج صيدليتي مبني بنواة 64-bit ولا يعمل إطلاقاً على أنظمة 32-bit.
    echo الحل: يجب تثبيت نسخة Windows 64-bit على هذا الجهاز.
    echo معالج جهازك (البروسيسور) يدعم 64-bit غالباً.
    echo.
    pause
    exit /b 1
)

echo [+] معمارية النظام: 64-bit (متوافق مع المعالج).

:: 2. فحص إصدار الويندوز
for /f "tokens=4-5 delims=[.] " %%i in ('ver') do set WINVER=%%i.%%j
echo [+] إصدار الويندوز المكتشف: %WINVER%

if "%WINVER%"=="6.1" (
    echo [+] تم تأكيد أن النظام هو Windows 7.
) else (
    echo [i] النظام ليس Windows 7 (قد يكون Windows 10/11 أو أحدث).
)

echo.
echo =====================================================================
echo              المتطلبات الأساسية الإلزامية لويندوز 7:
echo =====================================================================
echo 1. حزمة الخدمة الأولى Windows 7 Service Pack 1 (SP1).
echo 2. تحديث مايكروسوفت لدعم DirectX 11.1 (رقم التحديث: KB2670838).
echo 3. حزمة تشغيل البرامج Microsoft Visual C++ 2015-2022 Redistributable (x64).
echo 4. أداة التوافق الموسع VxKex (API Extension for Windows 7).
echo =====================================================================
echo.

echo هل ترغب في فتح روابط التنزيل الرسمية للمتطلبات تلقائياً؟
echo اضغط [1] لتحميل وتثبيت الحزم المطلوبة لويندوز 7.
echo اضغط [2] للخروج.
set /p choice=اختر (1 أو 2): 

if "%choice%"=="1" (
    echo.
    echo [*] جاري فتح صفحات التحميل الرسمية والمباشرة...
    start https://aka.ms/vs/17/release/vc_redist.x64.exe
    start https://www.catalog.update.microsoft.com/Search.aspx?q=KB2670838
    start https://github.com/vxiiduu/VxKex/releases/latest
    echo.
    echo [+] تم فتح الروابط في المتصفح.
    echo بمجرد تثبيت Visual C++ وأداة VxKex، سيعمل البرنامج على ويندوز 7 مباشرة.
)

echo.
pause
