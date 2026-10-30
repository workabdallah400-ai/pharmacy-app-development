@echo off
chcp 65001 >nul
title فحص تشغيل برنامج صيدليتي على Windows 7
color 0B
setlocal

set "APPDIR=%LOCALAPPDATA%\Programs\PharmacyPOS"
if not exist "%APPDIR%\pharmacy_pos.exe" if exist "%ProgramFiles%\PharmacyPOS\pharmacy_pos.exe" set "APPDIR=%ProgramFiles%\PharmacyPOS"
set "MISSING=0"
set "VCOK=1"

echo =====================================================================
echo        فحص تشغيل برنامج صيدليتي على Windows 7 (64-bit)
echo =====================================================================
echo.
echo  بدءا من الإصدار 1.4.3 يعمل البرنامج على Windows 7 مباشرة.
echo  النسخة تحتوي على طبقة توافق مدمجة (ملفات KEX*.dll) تكمل دوال
echo  النظام الناقصة، فلا تحتاج VxKex ولا أي برنامج آخر.
echo.
echo  هذا الملف يفحص الجهاز ويتأكد أن كل المتطلبات موجودة.
echo.

rem ---------- 1) معمارية النظام ----------
if "%PROCESSOR_ARCHITECTURE%"=="x86" if "%PROCESSOR_ARCHITEW6432%"=="" goto :arch_32
echo [+] معمارية النظام: 64-bit.
goto :arch_done

:arch_32
color 0C
echo [خطأ] نظام التشغيل المثبت 32-bit (x86).
echo البرنامج مبني 64-bit ولا يعمل على نظام 32-bit إطلاقا.
echo الحل: تثبيت Windows 10 أو 11 نسخة 64-bit، أو ترقية الجهاز.
echo.
pause
exit /b 1

:arch_done

rem ---------- 2) إصدار النظام ----------
for /f "tokens=4-5 delims=[.] " %%i in ('ver') do set "WINVER=%%i.%%j"
echo [+] إصدار النظام: %WINVER%
if "%WINVER%"=="6.1" goto :ver_done
echo [i] هذا الجهاز ليس Windows 7 (غالبا Windows 10/11).
echo     إن كان البرنامج يعمل فلا حاجة لهذا الملف.
:ver_done
echo.

rem ---------- 3) حزمة Visual C++ ----------
reg query "HKLM\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64" /v Installed >nul 2>&1
if not errorlevel 1 goto :vc_ok
set "VCOK=0"
echo [!] حزمة Visual C++ 2015-2022 غير مثبتة على هذا الجهاز.
goto :vc_done

:vc_ok
echo [+] حزمة Visual C++ 2015-2022 مثبتة.

:vc_done

rem ---------- 4) ملفات طبقة التوافق ----------
for %%f in (KEXPATH.dll KEXSYNC.dll KEXWS2.dll KEXNT.dll KEXPSYS.dll KEXKRNL.dll) do call :checkfile "%%f"
if "%MISSING%"=="0" goto :files_done
echo.
echo     أحد ملفات طبقة التوافق مفقود. أعد تثبيت البرنامج فوق نفسه،
echo     وأضف مجلد البرنامج إلى استثناءات برنامج الحماية.
:files_done
echo.

echo =====================================================================
echo                    الخطوات المطلوبة إن لم يعمل البرنامج
echo =====================================================================
echo   1. تحديثات Windows Update (وأي Service Pack ناقص).
echo   2. تحديث DirectX 11.1 لويندوز 7 (KB2670838).
echo   3. حزمة Visual C++ 2015-2022 (x64): redist\vc_redist.x64.exe
echo   4. إعادة تثبيت البرنامج فوق نفسه إن كانت ملفات KEX*.dll ناقصة.
echo   5. الحل الاحتياطي فقط: KexSetup_Release_1_2_2_2316.exe هنا.
echo =====================================================================
echo.

if exist "%APPDIR%\pharmacy_pos.exe" goto :app_ok
echo [i] لم أجد البرنامج في المسار الافتراضي:
echo     %APPDIR%
echo     إن كنت ثبته في مكان آخر فافحص ذلك المجلد يدويا.
echo.
:app_ok

rem ---------- تثبيت Visual C++ إن لزم ----------
if "%VCOK%"=="1" goto :ask_kex
set "REDIST=%~dp0..\redist\vc_redist.x64.exe"
if not exist "%REDIST%" goto :ask_kex
choice /c 12 /n /m "هل تريد تثبيت حزمة Visual C++ الآن؟ [1] نعم  [2] لا: "
if errorlevel 2 goto :ask_kex
echo [*] جارٍ تثبيت حزمة Visual C++...
"%REDIST%" /install /quiet /norestart
echo [i] إن ظهرت رسالة صلاحيات المدير فاضغط نعم، ثم أعد تشغيل الجهاز.
echo.

rem ---------- VxKex: حل احتياطي فقط ----------
:ask_kex
if not exist "%~dp0KexSetup_Release_1_2_2_2316.exe" goto :end
choice /c 12 /n /m "لم تعمل بقية الحلول؟ هل تريد تثبيت VxKex كحل احتياطي؟ [1] نعم  [2] لا: "
if errorlevel 2 goto :end
echo [*] جارٍ تشغيل مثبت VxKex...
start "" "%~dp0KexSetup_Release_1_2_2_2316.exe"
echo.
echo [+] أكمل خطوات التثبيت ثم أعد تشغيل الجهاز.
echo.

:end
echo =====================================================================
echo                    تفعيل VxKex (حل احتياطي فقط)
echo =====================================================================
echo   لا تحتاج هذه الخطوات إلا لو استمرت المشكلة بعد كل ما سبق:
echo   1. اضغط بزر الفأرة الأيمن على الملف:
echo        %%LOCALAPPDATA%%\Programs\PharmacyPOS\pharmacy_pos.exe
echo      ثم اختر: Properties (خصائص).
echo   2. افتح تبويب: VxKex (أو شغّل KexConfig من قائمة ابدأ).
echo   3. فعّل: [Enable VxKex for this program] واختر: Windows 10.
echo   4. اضغط OK ثم شغّل البرنامج من اختصار صيدليتي.
echo.
echo للتفاصيل الكاملة افتح الملف: دليل_تشغيل_ويندوز_7.txt
echo.
pause
exit /b 0

:checkfile
if exist "%APPDIR%\%~1" goto :cf_ok
echo [!] مفقود: %~1
set "MISSING=1"
goto :cf_end
:cf_ok
echo [+] موجود: %~1
:cf_end
goto :eof
