/*
 * shim.c — طبقة توافق صغيرة داخلية لبرنامج «صيدليتي» على Windows 7
 *
 *  الفكرة: محرك Flutter (flutter_windows.dll) يستورد 8 دوال أُضيفت في
 *  Windows 8/8.1/10. هذا الملف يوفّرها، وأي دالة موجودة أصلًا في النظام
 *  (Windows 8+) تُمرَّر إليها كما هي، فلا يتغير سلوك البرنامج على
 *  Windows 10/11 إطلاقًا.
 *
 *  الملف الواحد يُبنى 5 مرات (انظر build.ps1) لينتج 5 ملفات DLL:
 *    KEXPATH.dll  — PathCch* / PathAllocCanonicalize
 *    KEXSYNC.dll  — WaitOnAddress / WakeByAddress*
 *    KEXWS2.dll   — GetHostNameW (+ تمرير باقي دوال WS2_32)
 *    KEXNT.dll    — RtlAddGrowableFunctionTable / RtlDeleteGrowableFunctionTable
 *    KEXPSYS.dll  — VariantCompare
 *
 *  متغير بيئة KEXSHIM_FORCE_FALLBACK=1 يجبر استخدام البدائل حتى على
 *  Windows 10/11 (للاختبار ومقارنة السلوك مع النظام الأصلي).
 */

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <winsock2.h>
#include <ws2tcpip.h>
#include <pathcch.h>
#include <propvarutil.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#define KEX_MAX_PATH PATHCCH_MAX_CCH

/* ------------------------------------------------------------------ */
/*  أدوات عامة                                                        */
/* ------------------------------------------------------------------ */

static BOOL KexForceFallback(void) {
  static int cached = -1;
  if (cached < 0) {
    wchar_t buf[8];
    DWORD n = GetEnvironmentVariableW(L"KEXSHIM_FORCE_FALLBACK", buf, 8);
    cached = (n > 0 && buf[0] != L'0') ? 1 : 0;
  }
  return cached == 1;
}

static FARPROC KexNative(const wchar_t* module, const char* proc) {
  if (KexForceFallback()) return NULL;
  HMODULE m = GetModuleHandleW(module);
  if (m == NULL) m = LoadLibraryW(module);
  return m ? GetProcAddress(m, proc) : NULL;
}

static BOOL KexIsSep(wchar_t c) { return c == L'\\'; }

/* مسار مطلق بالكامل: C:\x أو \\server\share */
static BOOL KexIsAbsolute(const wchar_t* p) {
  if (p == NULL) return FALSE;
  if (KexIsSep(p[0]) && KexIsSep(p[1])) return TRUE;
  if (((p[0] >= L'A' && p[0] <= L'Z') || (p[0] >= L'a' && p[0] <= L'z')) &&
      p[1] == L':' && KexIsSep(p[2])) {
    return TRUE;
  }
  return FALSE;
}

/* \x — متعلق بجذر المشغّل الحالي (بدون حرف قرص) */
static BOOL KexIsRootRelative(const wchar_t* p) {
  return p && KexIsSep(p[0]) && !KexIsSep(p[1]);
}

/* ------------------------------------------------------------------ */
/*  PathCchCombineEx / PathAllocCanonicalize / PathCchRemoveFileSpec   */
/* ------------------------------------------------------------------ */

typedef struct {
  wchar_t buf[KEX_MAX_PATH];
  size_t len;
} KexPath;

static void KexCopyRoot(const wchar_t* src, size_t* consumed, KexPath* out) {
  out->len = 0;
  out->buf[0] = L'\0';
  size_t i = 0;

  /* UNC: \\server\share */
  if (KexIsSep(src[0]) && KexIsSep(src[1])) {
    out->buf[out->len++] = L'\\';
    out->buf[out->len++] = L'\\';
    i = 2;
    while (src[i] && !KexIsSep(src[i])) out->buf[out->len++] = src[i++];
    if (KexIsSep(src[i])) {
      while (KexIsSep(src[i])) i++;
      out->buf[out->len++] = L'\\';
    }
    while (src[i] && !KexIsSep(src[i])) out->buf[out->len++] = src[i++];
    out->buf[out->len] = L'\0';
    *consumed = i;
    return;
  }

  /* X:\ أو X: */
  if ((((src[0] >= L'A' && src[0] <= L'Z') || (src[0] >= L'a' && src[0] <= L'z'))) &&
      src[1] == L':') {
    out->buf[out->len++] = src[0];
    out->buf[out->len++] = L':';
    out->buf[out->len] = L'\0';
    *consumed = 2;
    return;
  }

  /* \x */
  if (KexIsSep(src[0])) {
    out->buf[out->len++] = L'\\';
    out->buf[out->len] = L'\0';
    size_t j = 0;
    while (KexIsSep(src[j])) j++;
    *consumed = j;
    return;
  }

  *consumed = 0;
}

/* يبسط ". و".." فقط، ويحافظ على الفواصل المكرّرة والفواصل الأخيرة
   تمامًا كما تفعل دوال PathCch في Windows. */
static void KexCanonicalize(const wchar_t* src, KexPath* out) {
  size_t i = 0;
  KexCopyRoot(src, &i, out);

  size_t marks[256];
  size_t nmarks = 0;
  BOOL last_real = FALSE;
  BOOL prev_dropped = FALSE;

  for (;;) {
    size_t seps_start = i;
    while (src[i] == L'\\') i++;
    size_t seps = i - seps_start;

    if (src[i] == L'\0') {
      if (seps > 0 && (last_real || nmarks == 0) &&
          out->len + seps < KEX_MAX_PATH) {
        for (size_t k = 0; k < seps; k++) out->buf[out->len++] = L'\\';
      }
      break;
    }

    size_t comp_start = i;
    while (src[i] && src[i] != L'\\') i++;
    size_t clen = i - comp_start;

    if (clen == 1 && src[comp_start] == L'.') {
      last_real = FALSE;
      prev_dropped = TRUE;
      continue;
    }
    if (clen == 2 && src[comp_start] == L'.' && src[comp_start + 1] == L'.') {
      if (nmarks > 0) out->len = marks[--nmarks];
      last_real = FALSE;
      prev_dropped = TRUE;
      continue;
    }

    if (out->len == 0 && prev_dropped) seps = 0;
    if (out->len + seps + clen + 1 >= KEX_MAX_PATH) break;

    size_t mark = out->len;
    for (size_t k = 0; k < seps; k++) out->buf[out->len++] = L'\\';
    for (size_t k = 0; k < clen; k++) out->buf[out->len++] = src[comp_start + k];
    if (nmarks < 256) marks[nmarks++] = mark;
    last_real = TRUE;
    prev_dropped = FALSE;
  }

  /* إذا كان المسار "C:\.." فقط، يبقى جذر القرص بفاصله */
  if (nmarks == 0 && out->len == 2 && out->buf[1] == L':' &&
      KexIsSep(src[2]) && out->len + 2 < KEX_MAX_PATH) {
    out->buf[out->len++] = L'\\';
  }

  out->buf[out->len] = L'\0';
}

typedef HRESULT(WINAPI* PFN_PathCchCombineEx)(PWSTR, size_t, PCWSTR, PCWSTR, ULONG);
typedef HRESULT(WINAPI* PFN_PathAllocCanonicalize)(PCWSTR, ULONG, PWSTR*);
typedef HRESULT(WINAPI* PFN_PathCchRemoveFileSpec)(PWSTR, size_t);

HRESULT WINAPI PathCchCombineEx(PWSTR pszPathOut, size_t cchPathOut,
                               PCWSTR pszPathIn, PCWSTR pszMore,
                               ULONG dwFlags) {
  static PFN_PathCchCombineEx native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_PathCchCombineEx)KexNative(L"kernelbase.dll", "PathCchCombineEx");
    resolved = TRUE;
  }
  if (native) return native(pszPathOut, cchPathOut, pszPathIn, pszMore, dwFlags);

  if (pszPathOut == NULL || cchPathOut == 0 || cchPathOut > KEX_MAX_PATH)
    return E_INVALIDARG;
  if (pszMore == NULL) return E_INVALIDARG;

  wchar_t raw[KEX_MAX_PATH];
  raw[0] = L'\0';

  if (KexIsAbsolute(pszMore) || pszPathIn == NULL || pszPathIn[0] == L'\0') {
    if (wcscpy_s(raw, KEX_MAX_PATH, pszMore) != 0)
      return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
  } else if (KexIsRootRelative(pszMore)) {
    /* \x : يُركَّب على جذر المسار الأول (حرف القرص أو بداية UNC) */
    KexPath root;
    size_t consumed = 0;
    KexCopyRoot(pszPathIn, &consumed, &root);
    if (root.len == 0) {
      root.buf[0] = L'\\';
      root.len = 1;
    }
    if (root.buf[root.len - 1] != L'\\') {
      root.buf[root.len++] = L'\\';
      root.buf[root.len] = L'\0';
    }
    if (root.len + wcslen(pszMore) >= KEX_MAX_PATH)
      return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
    wcscpy_s(raw, KEX_MAX_PATH, root.buf);
    wcscat_s(raw, KEX_MAX_PATH, pszMore + 1);
  } else {
    size_t in_len = wcslen(pszPathIn);
    if (in_len + 1 + wcslen(pszMore) + 1 >= KEX_MAX_PATH)
      return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
    wcscpy_s(raw, KEX_MAX_PATH, pszPathIn);
    if (pszMore[0] != L'\0') {
      if (!KexIsSep(raw[in_len - 1])) wcscat_s(raw, KEX_MAX_PATH, L"\\");
      wcscat_s(raw, KEX_MAX_PATH, pszMore);
    }
  }

  KexPath canon;
  KexCanonicalize(raw, &canon);

  if (canon.len >= cchPathOut) return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
  if (wcsncpy_s(pszPathOut, cchPathOut, canon.buf, _TRUNCATE) != 0)
    return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
  return S_OK;
}

HRESULT WINAPI PathAllocCanonicalize(PCWSTR pszPathIn, ULONG dwFlags,
                                    PWSTR* ppszPathOut) {
  static PFN_PathAllocCanonicalize native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_PathAllocCanonicalize)KexNative(L"kernelbase.dll",
                                                  "PathAllocCanonicalize");
    resolved = TRUE;
  }
  if (native) return native(pszPathIn, dwFlags, ppszPathOut);

  if (ppszPathOut == NULL) return E_INVALIDARG;
  *ppszPathOut = NULL;
  if (pszPathIn == NULL) return S_OK;

  KexPath canon;
  KexCanonicalize(pszPathIn, &canon);

  size_t bytes = (canon.len + 1) * sizeof(wchar_t);
  PWSTR out = (PWSTR)LocalAlloc(LPTR, bytes);
  if (out == NULL) return E_OUTOFMEMORY;
  wmemcpy(out, canon.buf, canon.len + 1);
  *ppszPathOut = out;
  return S_OK;
}

HRESULT WINAPI PathCchRemoveFileSpec(PWSTR pszPath, size_t cchPath) {
  static PFN_PathCchRemoveFileSpec native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_PathCchRemoveFileSpec)KexNative(L"kernelbase.dll",
                                                  "PathCchRemoveFileSpec");
    resolved = TRUE;
  }
  if (native) return native(pszPath, cchPath);

  if (pszPath == NULL || cchPath == 0 || cchPath > KEX_MAX_PATH)
    return E_INVALIDARG;

  size_t len = wcsnlen(pszPath, cchPath);
  if (len == cchPath) return E_INVALIDARG;
  if (len == 0) return S_FALSE;

  size_t p = len;
  while (p > 0 && pszPath[p - 1] != L'\\') p--;
  if (p == 0) {
    /* لا يوجد فاصل: احذف الكل */
    pszPath[0] = L'\0';
    return S_OK;
  }

  size_t cut = p - 1;
  /* لا تحذف جذر القرص "C:\" */
  if (cut == 2 && pszPath[1] == L':') cut = 3;
  if (cut >= len) return S_FALSE;

  pszPath[cut] = L'\0';
  return S_OK;
}

/* ------------------------------------------------------------------ */
/*  WaitOnAddress / WakeByAddressSingle / WakeByAddressAll            */
/* ------------------------------------------------------------------ */

typedef struct KexWaitEntry {
  void* key;
  HANDLE event;
  LONG waiters;
  struct KexWaitEntry* next;
} KexWaitEntry;

static CRITICAL_SECTION g_wait_cs;
static INIT_ONCE g_wait_once = INIT_ONCE_STATIC_INIT;
static KexWaitEntry* g_wait_head = NULL;

static BOOL CALLBACK KexWaitInit(PINIT_ONCE once, PVOID param, PVOID* ctx) {
  (void)once; (void)param; (void)ctx;
  InitializeCriticalSection(&g_wait_cs);
  return TRUE;
}

static void KexWaitEnsureInit(void) {
  InitOnceExecuteOnce(&g_wait_once, KexWaitInit, NULL, NULL);
}

typedef BOOL(WINAPI* PFN_WaitOnAddress)(volatile VOID*, PVOID, SIZE_T, DWORD);
typedef VOID(WINAPI* PFN_WakeByAddress)(PVOID);

BOOL WINAPI WaitOnAddress(volatile VOID* Address, PVOID CompareAddress,
                          SIZE_T AddressSize, DWORD dwMilliseconds) {
  static PFN_WaitOnAddress native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_WaitOnAddress)KexNative(L"kernelbase.dll", "WaitOnAddress");
    if (!native) native = (PFN_WaitOnAddress)KexNative(L"kernel32.dll", "WaitOnAddress");
    resolved = TRUE;
  }
  if (native) return native(Address, CompareAddress, AddressSize, dwMilliseconds);

  if (Address == NULL || CompareAddress == NULL || AddressSize > 8) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  /* مقارنة غير ذرّية لكنها كافية للاستخدام المقصود (إعادة الفحص بعد الاستيقاظ) */
  if (memcmp((const void*)Address, CompareAddress, AddressSize) != 0) return TRUE;

  KexWaitEnsureInit();
  EnterCriticalSection(&g_wait_cs);
  if (memcmp((const void*)Address, CompareAddress, AddressSize) != 0) {
    LeaveCriticalSection(&g_wait_cs);
    return TRUE;
  }
  KexWaitEntry* e = g_wait_head;
  while (e && e->key != (void*)Address) e = e->next;
  if (e == NULL) {
    e = (KexWaitEntry*)calloc(1, sizeof(KexWaitEntry));
    if (e == NULL) {
      LeaveCriticalSection(&g_wait_cs);
      SetLastError(ERROR_NOT_ENOUGH_MEMORY);
      return FALSE;
    }
    e->key = (void*)Address;
    e->event = CreateEventW(NULL, FALSE, FALSE, NULL);
    if (e->event == NULL) {
      free(e);
      LeaveCriticalSection(&g_wait_cs);
      return FALSE;
    }
    e->next = g_wait_head;
    g_wait_head = e;
  }
  InterlockedIncrement(&e->waiters);
  LeaveCriticalSection(&g_wait_cs);

  DWORD wr = WaitForSingleObject(e->event, dwMilliseconds);

  EnterCriticalSection(&g_wait_cs);
  if (InterlockedDecrement(&e->waiters) == 0) {
    KexWaitEntry** pp = &g_wait_head;
    while (*pp && *pp != e) pp = &(*pp)->next;
    if (*pp == e) *pp = e->next;
    CloseHandle(e->event);
    free(e);
  }
  LeaveCriticalSection(&g_wait_cs);

  if (wr == WAIT_FAILED) return FALSE;
  return TRUE;
}

VOID WINAPI WakeByAddressSingle(PVOID Address) {
  static PFN_WakeByAddress native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_WakeByAddress)KexNative(L"kernelbase.dll", "WakeByAddressSingle");
    if (!native) native = (PFN_WakeByAddress)KexNative(L"kernel32.dll", "WakeByAddressSingle");
    resolved = TRUE;
  }
  if (native) { native(Address); return; }

  KexWaitEnsureInit();
  EnterCriticalSection(&g_wait_cs);
  for (KexWaitEntry* e = g_wait_head; e; e = e->next) {
    if (e->key == Address) { SetEvent(e->event); break; }
  }
  LeaveCriticalSection(&g_wait_cs);
}

VOID WINAPI WakeByAddressAll(PVOID Address) {
  static PFN_WakeByAddress native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_WakeByAddress)KexNative(L"kernelbase.dll", "WakeByAddressAll");
    if (!native) native = (PFN_WakeByAddress)KexNative(L"kernel32.dll", "WakeByAddressAll");
    resolved = TRUE;
  }
  if (native) { native(Address); return; }

  KexWaitEnsureInit();
  EnterCriticalSection(&g_wait_cs);
  for (KexWaitEntry* e = g_wait_head; e; e = e->next) {
    if (e->key == Address) {
      LONG n = e->waiters;
      for (LONG i = 0; i < n; i++) SetEvent(e->event);
      break;
    }
  }
  LeaveCriticalSection(&g_wait_cs);
}

/* ------------------------------------------------------------------ */
/*  GetHostNameW                                                       */
/* ------------------------------------------------------------------ */

int WSAAPI GetHostNameW(PWSTR name, int namelen) {
  static int(WSAAPI * native)(PWSTR, int) = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (int(WSAAPI*)(PWSTR, int))KexNative(L"ws2_32.dll", "GetHostNameW");
    resolved = TRUE;
  }
  if (native) return native(name, namelen);

  if (name == NULL || namelen < 2) {
    WSASetLastError(WSAEFAULT);
    return SOCKET_ERROR;
  }
  DWORD size = (DWORD)namelen;
  if (!GetComputerNameExW(ComputerNameDnsHostname, name, &size)) {
    WSASetLastError(WSAEFAULT);
    return SOCKET_ERROR;
  }
  return 0;
}

/* ------------------------------------------------------------------ */
/*  RtlAddGrowableFunctionTable / RtlDeleteGrowableFunctionTable       */
/* ------------------------------------------------------------------ */

typedef ULONG(NTAPI* PFN_RtlAddGrowable)(PVOID*, PRUNTIME_FUNCTION, DWORD, DWORD,
                                         ULONG_PTR, ULONG_PTR);
typedef VOID(NTAPI* PFN_RtlDeleteGrowable)(PVOID);

ULONG NTAPI RtlAddGrowableFunctionTable(PVOID* DynamicTable,
                                        PRUNTIME_FUNCTION FunctionTable,
                                        DWORD EntryCount, DWORD MaximumEntryCount,
                                        ULONG_PTR RangeBase, ULONG_PTR RangeEnd) {
  static PFN_RtlAddGrowable native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_RtlAddGrowable)KexNative(L"ntdll.dll", "RtlAddGrowableFunctionTable");
    resolved = TRUE;
  }
  if (native)
    return native(DynamicTable, FunctionTable, EntryCount, MaximumEntryCount,
                  RangeBase, RangeEnd);

  /* على Windows 7 لا يوجد JIT يحتاج تسجيل جداول الاستثناءات */
  (void)FunctionTable; (void)EntryCount; (void)MaximumEntryCount;
  (void)RangeBase; (void)RangeEnd;
  if (DynamicTable) *DynamicTable = NULL;
  return 0; /* STATUS_SUCCESS */
}

VOID NTAPI RtlDeleteGrowableFunctionTable(PVOID DynamicTable) {
  static PFN_RtlDeleteGrowable native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_RtlDeleteGrowable)KexNative(L"ntdll.dll",
                                              "RtlDeleteGrowableFunctionTable");
    resolved = TRUE;
  }
  if (native) { native(DynamicTable); return; }
  (void)DynamicTable;
}

/* ------------------------------------------------------------------ */
/*  VariantCompare                                                     */
/* ------------------------------------------------------------------ */

int WINAPI VariantCompare(REFVARIANT var1, REFVARIANT var2) {
  static int(WINAPI * native)(REFVARIANT, REFVARIANT) = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (int(WINAPI*)(REFVARIANT, REFVARIANT))KexNative(L"propsys.dll",
                                                             "VariantCompare");
    resolved = TRUE;
  }
  if (native) return native(var1, var2);

  const VARIANT* a = var1;
  const VARIANT* b = var2;
  if (a == NULL && b == NULL) return 0;
  if (a == NULL) return -1;
  if (b == NULL) return 1;

  if (a->vt != b->vt) return (a->vt < b->vt) ? -1 : 1;

  switch (a->vt) {
    case VT_EMPTY:
    case VT_NULL:
      return 0;
    case VT_BOOL:
      return (a->boolVal == b->boolVal) ? 0 : (a->boolVal < b->boolVal ? -1 : 1);
    case VT_I1: case VT_UI1: case VT_I2: case VT_UI2: case VT_I4: case VT_UI4:
    case VT_I8: case VT_UI8: case VT_INT: case VT_UINT:
      if (a->llVal == b->llVal) return 0;
      return (a->llVal < b->llVal) ? -1 : 1;
    case VT_R4: case VT_R8: case VT_CY: case VT_DATE:
      if (a->dblVal == b->dblVal) return 0;
      return (a->dblVal < b->dblVal) ? -1 : 1;
    case VT_BSTR: {
      if (a->bstrVal == NULL && b->bstrVal == NULL) return 0;
      if (a->bstrVal == NULL) return -1;
      if (b->bstrVal == NULL) return 1;
      int c = wcscmp(a->bstrVal, b->bstrVal);
      return (c < 0) ? -1 : (c > 0 ? 1 : 0);
    }
    default: {
      PROPVARIANT pa, pb;
      PropVariantInit(&pa);
      PropVariantInit(&pb);
      if (SUCCEEDED(VariantToPropVariant(a, &pa)) &&
          SUCCEEDED(VariantToPropVariant(b, &pb))) {
        int c = PropVariantCompareEx(&pa, &pb, PVCF_TREATEMPTYASGREATERTHAN, 0);
        PropVariantClear(&pa);
        PropVariantClear(&pb);
        return c;
      }
      PropVariantClear(&pa);
      PropVariantClear(&pb);
      return 0;
    }
  }
}

/* ------------------------------------------------------------------ */
/*  KEXKRNL.dll — توافق Windows 7 لنواة KERNEL32                      */
/* ------------------------------------------------------------------ */

/* 1. GetCurrentThreadStackLimits */
typedef VOID(WINAPI* PFN_GetCurrentThreadStackLimits)(ULONG_PTR*, ULONG_PTR*);

VOID WINAPI GetCurrentThreadStackLimits(ULONG_PTR* lowLimit, ULONG_PTR* highLimit) {
  static PFN_GetCurrentThreadStackLimits native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_GetCurrentThreadStackLimits)KexNative(L"kernel32.dll",
                                                       "GetCurrentThreadStackLimits");
    resolved = TRUE;
  }
  if (native && !KexForceFallback()) {
    native(lowLimit, highLimit);
    return;
  }

  /* على Windows 7: قراءة حدود الـ Stack مباشرة من هيكل NT_TIB داخل الـ TEB */
  PNT_TIB tib = (PNT_TIB)NtCurrentTeb();
  if (lowLimit)  *lowLimit  = (ULONG_PTR)tib->StackLimit;
  if (highLimit) *highLimit = (ULONG_PTR)tib->StackBase;
}

/* 2. GetSystemTimePreciseAsFileTime */
typedef VOID(WINAPI* PFN_GetSystemTimePreciseAsFileTime)(LPFILETIME);

VOID WINAPI GetSystemTimePreciseAsFileTime(LPFILETIME lpSystemTimeAsFileTime) {
  static PFN_GetSystemTimePreciseAsFileTime native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_GetSystemTimePreciseAsFileTime)KexNative(L"kernel32.dll",
                                                          "GetSystemTimePreciseAsFileTime");
    resolved = TRUE;
  }
  if (native && !KexForceFallback()) {
    native(lpSystemTimeAsFileTime);
    return;
  }

  /* على Windows 7: GetSystemTimeAsFileTime كبديل مباشر */
  GetSystemTimeAsFileTime(lpSystemTimeAsFileTime);
}

/* 3. CreateFile2 */
typedef HANDLE(WINAPI* PFN_CreateFile2)(LPCWSTR, DWORD, DWORD, DWORD, LPCREATEFILE2_EXTENDED_PARAMETERS);

HANDLE WINAPI CreateFile2(LPCWSTR lpFileName, DWORD dwDesiredAccess,
                         DWORD dwShareMode, DWORD dwCreationDisposition,
                         LPCREATEFILE2_EXTENDED_PARAMETERS pCreateExParams) {
  static PFN_CreateFile2 native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_CreateFile2)KexNative(L"kernel32.dll", "CreateFile2");
    resolved = TRUE;
  }
  if (native && !KexForceFallback()) {
    return native(lpFileName, dwDesiredAccess, dwShareMode, dwCreationDisposition, pCreateExParams);
  }

  DWORD dwFlagsAndAttributes = 0;
  LPSECURITY_ATTRIBUTES lpSec = NULL;
  HANDLE hTemplate = NULL;

  if (pCreateExParams) {
    dwFlagsAndAttributes = pCreateExParams->dwFileAttributes |
                           pCreateExParams->dwFileFlags |
                           pCreateExParams->dwSecurityQosFlags;
    lpSec = pCreateExParams->lpSecurityAttributes;
    hTemplate = pCreateExParams->hTemplateFile;
  }

  return CreateFileW(lpFileName, dwDesiredAccess, dwShareMode, lpSec,
                     dwCreationDisposition, dwFlagsAndAttributes, hTemplate);
}

/* 4. CopyFile2 */
typedef HRESULT(WINAPI* PFN_CopyFile2)(PCWSTR, PCWSTR, COPYFILE2_EXTENDED_PARAMETERS*);

HRESULT WINAPI CopyFile2(PCWSTR pwszExistingFileName, PCWSTR pwszNewFileName,
                        COPYFILE2_EXTENDED_PARAMETERS* pExtendedParameters) {
  static PFN_CopyFile2 native = NULL;
  static BOOL resolved = FALSE;
  if (!resolved) {
    native = (PFN_CopyFile2)KexNative(L"kernel32.dll", "CopyFile2");
    resolved = TRUE;
  }
  if (native && !KexForceFallback()) {
    return native(pwszExistingFileName, pwszNewFileName, pExtendedParameters);
  }

  DWORD dwCopyFlags = 0;
  LPBOOL pfCancel = NULL;
  LPPROGRESS_ROUTINE pProg = NULL;
  LPVOID pvData = NULL;

  if (pExtendedParameters) {
    dwCopyFlags = pExtendedParameters->dwCopyFlags;
    pfCancel = pExtendedParameters->pfCancel;
    pProg = (LPPROGRESS_ROUTINE)pExtendedParameters->pProgressRoutine;
    pvData = pExtendedParameters->pvCallbackContext;
  }

  if (CopyFileExW(pwszExistingFileName, pwszNewFileName, pProg, pvData, pfCancel, dwCopyFlags)) {
    return S_OK;
  }
  return HRESULT_FROM_WIN32(GetLastError());
}

