# طبقة توافق Windows 7 — `win7shim`

هذه الطبقة هي التي تجعل «صيدليتي» يعمل على **Windows 7 (64-bit) مباشرة**،
بدون VxKex ولا أي أداة خارجية، وبدون أي تغيير في السلوك على Windows 10/11.

## المشكلة

محرك Flutter (`flutter_windows.dll`) يستورد ثماني دوال أُضيفت بعد Windows 7:

| المكتبة في ويندوز 10 | الدالة |
|---|---|
| `WS2_32.dll` | `GetHostNameW` |
| `api-ms-win-core-path-l1-1-0.dll` | `PathCchCombineEx`, `PathAllocCanonicalize`, `PathCchRemoveFileSpec` |
| `api-ms-win-core-synch-l1-2-0.dll` | `WaitOnAddress`, `WakeByAddressSingle` |
| `ntdll.dll` | `RtlAddGrowableFunctionTable`, `RtlDeleteGrowableFunctionTable` |
| `PROPSYS.dll` | `VariantCompare` |

كذلك ملف المحرك مبني بـ `/SUBSYSTEM:WINDOWS,10.00`، ومُحمِّل ويندوز 7 يرفض
أي ملف نسخة الـ subsystem فيه أكبر من نسخة النظام.

## الحل

1. **خمس مكتبات محلية** تُبنى من `src/shim.c` (مرة لكل ملف تصدير في `def/`).
   كل دالة تبحث عن النسخة الأصلية في النظام:
   - وُجدت (Windows 8+) ← تُمرَّر إليها كما هي.
   - لم توجد (Windows 7) ← يعمل البديل المكتوب داخل الطبقة.
2. **إعادة ربط المحرك**: `patch_imports.py` يعيد تسمية أسماء المكتبات داخل
   جدول استيراد `flutter_windows.dll` إلى أسماء الطبقة (كل اسم جديد أقصر من
   القديم أو بنفس طوله، فلا يتغيّر حجم الملف)، ويخفض نسخة الـ subsystem إلى
   6.01.
3. **التوزيع**: المكتبات الخمس تُنسخ بجانب `flutter_windows.dll`، ويضمّنها
   المُثبّت تلقائيًا. **لا تحذفها ولا تفصلها عن المحرك**، وإلا يفشل التشغيل
   بالرمز `0xC0000138` (STATUS_ORDINAL_NOT_FOUND).

## البناء

```powershell
# 1) توليد جدول تصدير WS2_32 (نادرًا ما يُحتاج: فقط لو تغيّر المحرك)
python installer\win7shim\gen_ws2_def.py

# 2) بناء المكتبات الخمس
powershell -NoProfile -ExecutionPolicy Bypass -File installer\win7shim\build.ps1

# 3) نسخ المكتبات وربط المحرك
Copy-Item installer\win7shim\out\*.dll build\windows\x64\runner\Release -Force
python installer\win7shim\patch_imports.py
```

`tool/build_release.ps1` ينفّذ الخطوات 2 و3 تلقائيًا (الخطوة 5/6).

> المهم: نفّذ الربط **بعد كل** `flutter build windows --release`، لأن البناء
> ينسخ نسخة جديدة من المحرك.

## ملاحظات فنية

- `KEXWS2.dll` يصدّر 19 دالة **بالرقم التسلسلي (ordinal)** لأن المحرك يستوردها
  بهذه الطريقة؛ لذلك يُولَّد `def/KEXWS2.def` من جدول تصدير `ws2_32.dll`
  الحقيقي عبر `gen_ws2_def.py` بدل كتابته يدويًا.
- المكتبات مبنية بـ `/MT` (CRT ساكنة) فلا تضيف اعتمادية على UCRT في ويندوز 7.
- `KEXNT.dll` يمرّر `RtlUnwindEx` و`RtlCaptureStackBackTrace` و`VerSetConditionMask`
  و`RtlUnwind` إلى `ntdll` (موجودة في ويندوز 7 أصلًا).
- متغيّر البيئة `KEXSHIM_FORCE_FALLBACK=1` يجبر استخدام البدائل حتى على
  ويندوز 10/11 — للاختبار ومقارنة السلوك.

## التحقق قبل كل إصدار

```powershell
# كل استيراد (بالاسم وبالرقم) موجود في المكتبات المحلية
python _scratch\verify_exports.py     # RESULT: PASS

# مقارنة سلوك البديل مع النظام (0 اختلافات)
python _scratch\shim_test.py
$env:KEXSHIM_FORCE_FALLBACK='1'; python _scratch\shim_test.py

# محرك Flutter يُحمَّل بالوضعين
$env:KEXSHIM_FORCE_FALLBACK='1'; .\build\windows\x64\runner\Release\pharmacy_pos.exe
```

## حدود

- Windows 7 **32-bit** غير مدعوم (البرنامج 64-bit).
- الطبقة لا تعالج سوى الاستيراد **الستاتيكي**. لو حدّثنا Flutter مستقبلًا
  وأضاف المحرك دوال ويندوز 8+ جديدة، فإن `patch_imports.py` يطبع تنبيهًا
  بأي مكتبة `api-ms-win-*` متبقية — راجع التنبيه قبل الإصدار.
- VxKex بقي في مجلد `Win7_Compatibility_Kit` كحل احتياطي اختياري فقط.
