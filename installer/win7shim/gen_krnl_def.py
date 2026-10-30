# -*- coding: utf-8 -*-
"""يولّد def/KEXKRNL.def لجميع استيرادات KERNEL32 عبر ملفات التطبيق (المحرك و msvcp140).

الوظيفة:
يمرر كافة دوال KERNEL32 إلى KERNEL32 الأصلية عبر DLL Forwarding،
ما عدا الدوال الأربع الخاصة بويندوز 8+ التي نوفرها بأنفسنا داخل KEXKRNL.dll:
  - GetCurrentThreadStackLimits (Win 8.1)
  - GetSystemTimePreciseAsFileTime (Win 8)
  - CreateFile2 (Win 8)
  - CopyFile2 (Win 8)
لتوفير التوافق الكامل مع Windows 7 (64-bit).
"""

from __future__ import annotations

import os
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from patch_imports import PE

RELEASE_DIR = (
    pathlib.Path(__file__).resolve().parents[2]
    / "build"
    / "windows"
    / "x64"
    / "runner"
    / "Release"
)
REDIST_DIR = pathlib.Path(__file__).resolve().parent / "redist_dlls"
OUT = pathlib.Path(__file__).resolve().parent / "def" / "KEXKRNL.def"

OWN = {
    "GetCurrentThreadStackLimits",
    "GetSystemTimePreciseAsFileTime",
    "CreateFile2",
    "CopyFile2",
}


def main() -> None:
    kernel_funcs: set[str] = set()

    search_dirs = [RELEASE_DIR, REDIST_DIR]
    for d in search_dirs:
        if not d.exists():
            continue
        for item in d.glob("*"):
            if item.suffix.lower() in (".dll", ".exe") and not item.name.startswith("KEX"):
                try:
                    pe = PE(item.read_bytes())
                    for mod, entries in pe.imports():
                        if mod.lower() in ("kernel32.dll", "kexkrnl.dll"):
                            for kind, val in entries:
                                if kind == "name":
                                    kernel_funcs.add(val)
                except Exception:
                    pass

    if not kernel_funcs:
        raise SystemExit("لم يتم العثور على أي استيراد لـ KERNEL32!")

    lines = [
        "LIBRARY KEXKRNL",
        "EXPORTS",
    ]
    for own_fn in sorted(OWN):
        lines.append(f"    {own_fn}")

    for name in sorted(kernel_funcs):
        if name in OWN:
            continue
        lines.append(f"    {name}=KERNEL32.{name}")

    OUT.write_text("\r\n".join(lines) + "\r\n", encoding="ascii")
    print(
        f"تم توليد {OUT} بنجاح: {len(lines) - 2 - len(OWN)} دالة مُمرَّرة إلى KERNEL32 + {len(OWN)} دوال بديلة محلياً."
    )


if __name__ == "__main__":
    main()
