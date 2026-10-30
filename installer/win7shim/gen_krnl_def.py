# -*- coding: utf-8 -*-
"""يولّد def/KEXKRNL.def من جدول استيراد KERNEL32 في flutter_windows.dll.

الوظيفة:
يمرر جميع دوال KERNEL32 الـ 216 إلى KERNEL32 الأصلية عبر DLL Forwarding،
ما عدا GetCurrentThreadStackLimits التي نوفرها بأنفسنا داخل KEXKRNL.dll
لتوفير التوافق الكامل مع Windows 7 64-bit.
"""

from __future__ import annotations

import pathlib
import sys

# نستخدم فئة PE من patch_imports
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from patch_imports import PE

DEFAULT_ENGINE = (
    pathlib.Path(__file__).resolve().parents[2]
    / "build"
    / "windows"
    / "x64"
    / "runner"
    / "Release"
    / "flutter_windows.dll"
)
OUT = pathlib.Path(__file__).resolve().parent / "def" / "KEXKRNL.def"

OWN = {"GetCurrentThreadStackLimits"}


def main() -> None:
    engine_path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_ENGINE
    if not engine_path.exists():
        raise SystemExit(f"flutter_windows.dll not found at: {engine_path}")

    pe = PE(engine_path.read_bytes())
    kernel_funcs: set[str] = set()

    for mod, entries in pe.imports():
        if mod.lower() in ("kernel32.dll", "kexkrnl.dll"):
            for kind, val in entries:
                if kind == "name":
                    kernel_funcs.add(val)

    if not kernel_funcs:
        raise SystemExit("لم يتم العثور على أي استيراد لـ KERNEL32 في المحرك!")

    lines = [
        "LIBRARY KEXKRNL",
        "EXPORTS",
        "    GetCurrentThreadStackLimits",
    ]

    for name in sorted(kernel_funcs):
        if name in OWN:
            continue
        lines.append(f"    {name}=KERNEL32.{name}")

    OUT.write_text("\r\n".join(lines) + "\r\n", encoding="ascii")
    print(f"تم توليد {OUT} بنجاح: {len(lines) - 3} دالة مُمرَّرة إلى KERNEL32 + GetCurrentThreadStackLimits محلياً.")


if __name__ == "__main__":
    main()
