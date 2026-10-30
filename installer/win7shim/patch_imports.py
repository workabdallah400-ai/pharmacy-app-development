# -*- coding: utf-8 -*-
"""يربط flutter_windows.dll بملفات التوافق الخاصة بـ Windows 7.

المحرك يستورد 8 دوال غير موجودة في Windows 7 من 5 مكتبات. هذا السكربت يعيد
تسمية هذه المكتبات داخل جدول الاستيراد لتحمّل بدائلنا المحلية، بدون تغيير
أي بايت آخر في الملف (الأسماء الجديدة بنفس طول القديمة أو أقصر).

    python installer/win7shim/patch_imports.py [مسار flutter_windows.dll]

السكربت آمن للتشغيل المتكرر (idempotent)، ولا يعمل شيئًا لو كان الملف مربوطًا
بالفعل.
"""

from __future__ import annotations

import sys
import struct
from pathlib import Path

# المكتبة الأصلية -> البديل المحلي (يجب ألا يتجاوز طول الاسم الجديد القديم)
REPLACEMENTS = {
    "WS2_32.dll": "KEXWS2.dll",
    "ntdll.dll": "KEXNT.dll",
    "PROPSYS.dll": "KEXPSYS.dll",
    "api-ms-win-core-path-l1-1-0.dll": "KEXPATH.dll",
    "api-ms-win-core-synch-l1-2-0.dll": "KEXSYNC.dll",
    "KERNEL32.dll": "KEXKRNL.dll",
}

DEFAULT_DLL = (
    Path(__file__).resolve().parents[2]
    / "build"
    / "windows"
    / "x64"
    / "runner"
    / "Release"
    / "flutter_windows.dll"
)


class PE:
    def __init__(self, data: bytes) -> None:
        self.data = bytearray(data)
        if self.data[:2] != b"MZ":
            raise SystemExit("ليس ملف PE صالحًا: توقيع MZ غير موجود")
        e_lfanew = struct.unpack_from("<I", self.data, 0x3C)[0]
        if self.data[e_lfanew : e_lfanew + 4] != b"PE\0\0":
            raise SystemExit("ليس ملف PE صالحًا: توقيع PE غير موجود")
        coff = e_lfanew + 4
        self.number_of_sections = struct.unpack_from("<H", self.data, coff + 2)[0]
        opt_size = struct.unpack_from("<H", self.data, coff + 16)[0]
        opt = coff + 20
        magic = struct.unpack_from("<H", self.data, opt)[0]
        if magic == 0x20B:      # PE32+
            self.image_base = struct.unpack_from("<Q", self.data, opt + 24)[0]
            dd = opt + 112
        elif magic == 0x10B:    # PE32
            self.image_base = struct.unpack_from("<I", self.data, opt + 28)[0]
            dd = opt + 96
        else:
            raise SystemExit(f"صيغة اختيارية غير معروفة: {magic:#x}")
        self.opt = opt
        self.import_rva, self.import_size = struct.unpack_from("<II", self.data, dd + 8)
        self.sections = []
        sec = opt + opt_size
        for i in range(self.number_of_sections):
            base = sec + i * 40
            name = self.data[base : base + 8].rstrip(b"\0").decode("latin-1")
            vsize, vaddr, rawsize, rawptr = struct.unpack_from("<IIII", self.data, base + 8)
            self.sections.append((name, vaddr, max(vsize, rawsize), rawptr))

    def rva_to_offset(self, rva: int) -> int:
        for _name, vaddr, size, rawptr in self.sections:
            if vaddr <= rva < vaddr + size:
                return rva - vaddr + rawptr
        raise SystemExit(f"RVA خارج الأقسام: {rva:#x}")

    def read_cstr(self, rva: int) -> str:
        off = self.rva_to_offset(rva)
        end = self.data.find(b"\0", off)
        return self.data[off:end].decode("latin-1")

    def imports(self):
        """يولّد (اسم المكتبة، [(name/ord, القيمة)]) لكل وصف استيراد."""
        if self.import_rva == 0:
            return
        base = self.rva_to_offset(self.import_rva)
        index = 0
        while index < 4096:
            desc = base + index * 20
            oft, _tds, _fc, name_rva, _ft = struct.unpack_from("<IIIII", self.data, desc)
            if (oft, _tds, _fc, name_rva, _ft) == (0, 0, 0, 0, 0):
                return
            thunk = self.rva_to_offset(oft)
            entries = []
            j = 0
            while True:
                value = struct.unpack_from("<Q", self.data, thunk + j * 8)[0]
                if value == 0:
                    break
                if value >> 63:
                    entries.append(("ord", value & 0xFFFF))
                else:
                    entries.append(("name", self.read_cstr((value & 0x7FFFFFFF) + 2)))
                j += 1
            yield self.read_cstr(name_rva), entries
            index += 1


def patch_subsystem(pe: PE) -> bool:
    """يخفض نسخة الـ subsystem من 10.0 إلى 6.1 (Windows 7).

    محرك Flutter يُبنى حالياً بـ /SUBSYSTEM:WINDOWS,10.00، ومُحمِّل ويندوز 7
    يرفض أي ملف نسخة subsystem فيه أكبر من نسخة النظام (6.1). الحقلان
    معلوماتيان تماماً بعد التحميل، فلا تأثير على ويندوز 10/11.
    """
    off = pe.opt + 48
    major, minor = struct.unpack_from("<HH", pe.data, off)
    if (major, minor) <= (6, 1):
        return False
    struct.pack_into("<HH", pe.data, off, 6, 1)
    print(f"  subsystem {major}.{minor:02d} -> 6.01")
    return True


def patch(path: Path) -> tuple[int, bool]:
    pe = PE(path.read_bytes())
    if pe.import_rva == 0:
        raise SystemExit("لا يوجد جدول استيراد في الملف")

    base = pe.rva_to_offset(pe.import_rva)
    patched = 0
    index = 0
    while True:
        desc = base + index * 20
        entry = struct.unpack_from("<IIIII", pe.data, desc)
        if entry == (0, 0, 0, 0, 0):
            break
        name_rva = entry[3]
        old = pe.read_cstr(name_rva)
        new = REPLACEMENTS.get(old)
        if new:
            if len(new) > len(old):
                raise SystemExit(f"الاسم الجديد أطول من القديم: {old} -> {new}")
            off = pe.rva_to_offset(name_rva)
            pe.data[off : off + len(old) + 1] = new.encode("ascii").ljust(len(old) + 1, b"\0")
            print(f"  {old} -> {new}")
            patched += 1
        index += 1
        if index > 4096:
            raise SystemExit("جدول استيراد غير منطقي")

    sub_changed = patch_subsystem(pe)

    if patched or sub_changed:
        path.write_bytes(bytes(pe.data))
    return patched, sub_changed


def report_leftovers(path: Path) -> None:
    """تحذير لو بقي استيراد من مكتبات ويندوز 8/10 (تغيير محرك جديد في المستقبل)."""
    pe = PE(path.read_bytes())
    leftovers = []
    for mod, entries in pe.imports():
        low = mod.lower()
        if low.startswith("api-ms-win-") or low.startswith("ext-ms-") or low in {
            "shcore.dll", "dcomp.dll", "windows.media.dll",
        }:
            leftovers.append(mod)
    if leftovers:
        print("تنبيه: ما زالت هناك مكتبات ويندوز 8+/10 في جدول الاستيراد:")
        for mod in sorted(set(leftovers)):
            print("   ", mod)
        print("   راجع installer/win7shim/README.md قبل الإصدار.")


def main() -> None:
    targets = []
    if len(sys.argv) > 1:
        targets.append(Path(sys.argv[1]))
    else:
        targets.append(DEFAULT_DLL)
        release_msvcp = DEFAULT_DLL.parent / "msvcp140.dll"
        if release_msvcp.exists():
            targets.append(release_msvcp)
        redist_msvcp = Path(__file__).resolve().parent / "redist_dlls" / "msvcp140.dll"
        if redist_msvcp.exists():
            targets.append(redist_msvcp)

    for target in targets:
        if not target.exists():
            continue
        print(f"ربط توافق ويندوز 7: {target}")
        patched, sub_changed = patch(target)
        if patched:
            print(f"  تم ربط {patched} مكتبة/مكتبات بالبدائل المحلية.")
        else:
            print("  جدول الاستيراد مربوط بالبدائل بالفعل — لا تغيير.")
        if not sub_changed:
            print("  نسخة الـ subsystem متوافقة مع ويندوز 7 بالفعل.")
        report_leftovers(target)


if __name__ == "__main__":
    main()
