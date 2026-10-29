@echo off
chcp 65001 >nul
title أداة التنظيف الشامل — حذف برنامج صيدليتي من الجذور

echo =====================================================================
echo           أداة التنظيف الشامل وحذف برنامج «صيدليتي» من الجذور
echo =====================================================================
echo.
echo تحذير: هذا السكربت سيقوم بحذف:
echo   1. ملفات البرنامج ومجلدات التثبيت بالكامل.
echo   2. قاعدة البيانات السابقة، والإعدادات، وبيانات الترخيص.
echo   3. النسخ الاحتياطية السابقة وملفات التحديثات المؤقتة.
echo   4. الاختصارات من سطح المكتب وقائمة Start ومفاتيح التسجيل (Registry).
echo.
echo بعد الانتهاء، سيكون الجهاز نظيفاً 100%% كأنه لم يُثبت عليه البرنامج من قبل،
echo ويمكنك تثبيت أحدث إصدار (1.4.6) كنظام جديد ونظيف تماماً.
echo.
set /p confirm="هل أنت متأكد من المتابعة وحذف البرنامج وبياناته من الجذور؟ (اضغط Y للمتابعة أو N للإلغاء): "
if /i not "%confirm%"=="Y" (
    echo.
    echo تم إلغاء العملية بناءً على طلبك ولم يتم حذف أي شيء.
    pause
    exit /b
)

echo.
echo [1/6] إغلاق أي عمليات جارية للبرنامج...
taskkill /f /im pharmacy_pos.exe >nul 2>&1
taskkill /f /im PharmacyPOS-Setup*.exe >nul 2>&1

echo [2/6] تشغيل أداة إلغاء التثبيت الرسمية لإلغاء التسجيل...
if exist "%LOCALAPPDATA%\Programs\PharmacyPOS\unins000.exe" (
    start /wait "" "%LOCALAPPDATA%\Programs\PharmacyPOS\unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
)
if exist "%ProgramFiles%\PharmacyPOS\unins000.exe" (
    start /wait "" "%ProgramFiles%\PharmacyPOS\unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
)
if exist "%ProgramFiles(x86)%\PharmacyPOS\unins000.exe" (
    start /wait "" "%ProgramFiles(x86)%\PharmacyPOS\unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
)

echo [3/6] حذف مجلدات تثبيت البرنامج ومحرك التشغيل...
rmdir /s /q "%LOCALAPPDATA%\Programs\PharmacyPOS" >nul 2>&1
rmdir /s /q "%ProgramFiles%\PharmacyPOS" >nul 2>&1
rmdir /s /q "%ProgramFiles(x86)%\PharmacyPOS" >nul 2>&1

echo [4/6] حذف قواعد البيانات المحلية والإعدادات وسجلات AppData...
rmdir /s /q "%APPDATA%\Saidaliti" >nul 2>&1
rmdir /s /q "%APPDATA%\pharmacy_pos" >nul 2>&1
rmdir /s /q "%LOCALAPPDATA%\Saidaliti" >nul 2>&1
rmdir /s /q "%LOCALAPPDATA%\pharmacy_pos" >nul 2>&1

echo [5/6] حذف الاختصارات من سطح المكتب وقائمة Start...
del /f /q "%USERPROFILE%\Desktop\صيدليتي.lnk" >nul 2>&1
del /f /q "%PUBLIC%\Desktop\صيدليتي.lnk" >nul 2>&1
del /f /q "%USERPROFILE%\Desktop\Pharmacy POS.lnk" >nul 2>&1
del /f /q "%PUBLIC%\Desktop\Pharmacy POS.lnk" >nul 2>&1
rmdir /s /q "%APPDATA%\Microsoft\Windows\Start Menu\Programs\صيدليتي" >nul 2>&1
rmdir /s /q "%ProgramData%\Microsoft\Windows\Start Menu\Programs\صيدليتي" >nul 2>&1
del /f /q "%APPDATA%\Microsoft\Windows\Start Menu\Programs\صيدليتي.lnk" >nul 2>&1
del /f /q "%ProgramData%\Microsoft\Windows\Start Menu\Programs\صيدليتي.lnk" >nul 2>&1

echo [6/6] تنظيف سجلات الويندوز (Registry) والملفات المؤقتة...
reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\{B7A6C4E2-9F31-4C58-9E7A-3D2B1F8A6C05}_is1" /f >nul 2>&1
reg delete "HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\{B7A6C4E2-9F31-4C58-9E7A-3D2B1F8A6C05}_is1" /f >nul 2>&1
reg delete "HKLM\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{B7A6C4E2-9F31-4C58-9E7A-3D2B1F8A6C05}_is1" /f >nul 2>&1
reg delete "HKCU\Software\Saidaliti" /f >nul 2>&1
reg delete "HKCU\Software\PharmacyPOS" /f >nul 2>&1

del /f /q "%TEMP%\pharmacy_pos*" >nul 2>&1
del /f /q "%TEMP%\PharmacyPOS*" >nul 2>&1

echo.
echo =====================================================================
echo  تم حذف برنامج «صيدليتي» وكل ملحقاته وبياناته من الجذور بنجاح 100%%!
echo  الجهاز الآن نظيف تماماً ويمكنك تثبيت أحدث إصدار (1.4.6) الآن.
echo =====================================================================
echo.
pause
