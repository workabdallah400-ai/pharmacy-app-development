# -*- coding: utf-8 -*-
"""يولّد def/KEXWS2.def من جدول تصدير ws2_32.dll الحقيقي.

سبب الحاجة: محرك Flutter يستورد 19 دالة من WS2_32 **بالرقم التسلسلي**
(ordinal) لا بالاسم، فلا بد أن تصدّر البدائل نفس الأرقام.
"""

from __future__ import annotations

import pathlib
import struct
import sys

SYSTEM_WS2 = pathlib.Path(r"C:\Windows\System32\ws2_32.dll")
DEFAULT_ENGINE = (pathlib.Path(__file__).resolve().parents[2] / "build" / "windows" / "x64"
                  / "runner" / "Release" / "flutter_windows.dll")
OUT = pathlib.Path(__file__).resolve().parent / "def" / "KEXWS2.def"

# دوال يوفّرها البديل بأنفسنا (لا تُمرَّر للنظام)
OWN = {"GetHostNameW"}


class PE:
    def __init__(self, path: pathlib.Path) -> None:
        self.data = path.read_bytes()
        e = struct.unpack_from("<I", self.data, 0x3C)[0]
        coff = e + 4
        nsec = struct.unpack_from("<H", self.data, coff + 2)[0]
        optsize = struct.unpack_from("<H", self.data, coff + 16)[0]
        opt = coff + 20
        self.dd = opt + (112 if struct.unpack_from("<H", self.data, opt)[0] == 0x20B else 96)
        self.sections = []
        sec = opt + optsize
        for i in range(nsec):
            b = sec + i * 40
            vsize, vaddr, rawsize, rawptr = struct.unpack_from("<IIII", self.data, b + 8)
            self.sections.append((vaddr, max(vsize, rawsize), rawptr))

    def off(self, rva: int) -> int:
        for vaddr, size, rawptr in self.sections:
            if vaddr <= rva < vaddr + size:
                return rva - vaddr + rawptr
        raise SystemExit(f"rva {rva:#x} خارج الأقسام")

    def cstr(self, rva: int) -> str:
        o = self.off(rva)
        return self.data[o : self.data.find(b"\0", o)].decode("latin-1")

    def exports_by_ordinal(self) -> dict[int, str]:
        exp_rva = struct.unpack_from("<I", self.data, self.dd)[0]
        if not exp_rva:
            return {}
        d = self.off(exp_rva)
        (_chars, _tds, _maj, _min, name_rva, base, nfuncs, nnames,
         afuncs, anames, aords) = struct.unpack_from("<IIHHIIIIIII", self.data, d)
        named: dict[int, str] = {}
        for k in range(nnames):
            nrva = struct.unpack_from("<I", self.data, self.off(anames) + k * 4)[0]
            ordv = struct.unpack_from("<H", self.data, self.off(aords) + k * 2)[0]
            named[base + ordv] = self.cstr(nrva)
        result = {}
        for i in range(nfuncs):
            ordv = base + i
            addr = struct.unpack_from("<I", self.data, self.off(afuncs) + i * 4)[0]
            if addr and ordv in named:
                result[ordv] = named[ordv]
        return result

    def imports(self):
        imp_rva = struct.unpack_from("<I", self.data, self.dd + 8)[0]
        base = self.off(imp_rva)
        i = 0
        while True:
            desc = base + i * 20
            oft, _t, _f, nrva, _ft = struct.unpack_from("<IIIII", self.data, desc)
            if (oft, _t, _f, nrva, _ft) == (0, 0, 0, 0, 0):
                return
            mod = self.cstr(nrva)
            thunk = self.off(oft)
            entries = []
            j = 0
            while True:
                v = struct.unpack_from("<Q", self.data, thunk + j * 8)[0]
                if v == 0:
                    break
                if v >> 63:
                    entries.append(("ord", v & 0xFFFF))
                else:
                    entries.append(("name", self.cstr((v & 0x7FFFFFFF) + 2)))
                j += 1
            yield mod, entries
            i += 1


def engine_ws2_needs(engine_path: pathlib.Path):
    engine = PE(engine_path)
    ords: set[int] = set()
    names: set[str] = set()
    for mod, entries in engine.imports():
        if mod not in ("KEXWS2.dll", "WS2_32.dll"):
            continue
        for kind, val in entries:
            if kind == "ord":
                ords.add(val)
            else:
                names.add(val)
    return ords, names


def main() -> None:
    engine_path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_ENGINE
    ords, names = engine_ws2_needs(engine_path)
    ws2 = PE(SYSTEM_WS2)
    table = ws2.exports_by_ordinal()

    missing = sorted(o for o in ords if o not in table)
    if missing:
        raise SystemExit(f"أرقام تسلسلية غير معروفة في ws2_32: {missing}")

    wanted: dict[int, str] = {}
    for o in sorted(ords):
        wanted[o] = table[o]
    for n in sorted(names):
        if n in OWN:
            continue
        for o, nm in table.items():
            if nm == n:
                wanted.setdefault(o, n)
                break
        else:
            print(f"تحذير: {n} غير موجود في ws2_32", file=sys.stderr)

    lines = [
        "LIBRARY KEXWS2",
        "EXPORTS",
        "    GetHostNameW",
    ]
    for o, nm in sorted(wanted.items()):
        if nm in OWN:
            continue
        lines.append(f"    {nm}=WS2_32.{nm} @{o}")

    OUT.write_text("\r\n".join(lines) + "\r\n", encoding="ascii")
    print(f"تم توليد {OUT} بـ {len(lines) - 3} تصديرًا "
          f"({len(ords)} بالرقم التسلسلي + {len(names)} بالاسم)")


if __name__ == "__main__":
    main()
