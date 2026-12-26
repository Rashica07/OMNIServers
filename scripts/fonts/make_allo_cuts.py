#!/usr/bin/env python3
"""Cuts the variable Allo font into the four fixed weights both apps ship, and gives each cut its own name.

    python3 make_allo_cuts.py <Allo.ttf> <Allo-OFL.txt>

Needs `hb-subset` (HarfBuzz) on PATH, otherwise only the standard library. `hb-subset` sets the weight but keeps the
name "Allo Variable Friendly Regular" in every cut, so the systems could not tell Bold from Regular: the `name`,
`head` and `OS/2` tables are rewritten here. Allo is under the SIL Open Font License 1.1 with no reserved name.
"""
import pathlib, shutil, struct, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
TARGETS = [ROOT / "apps/mac/craftpanel-Swift/craftpanel-Swift/Resources", ROOT / "apps/desktop/src/CraftPanel.App/Assets/Fonts"]
CUTS = [("Regular", 400), ("Medium", 500), ("SemiBold", 600), ("Bold", 700)]
KEEP = {0, 5, 8, 9, 11, 12, 13, 14}   # copyright, version, maker and licence texts stay as they are


def tables(data: bytes) -> tuple[bytes, dict[str, bytes]]:
    count = struct.unpack(">H", data[4:6])[0]
    out = {}
    for i in range(count):
        tag, _, off, length = struct.unpack(">4sIII", data[12 + i * 16:28 + i * 16])
        out[tag.decode("latin-1")] = data[off:off + length]
    return data[:4], out


def checksum(b: bytes) -> int:
    b += b"\0" * (-len(b) % 4)
    return sum(struct.unpack(f">{len(b) // 4}I", b)) & 0xFFFFFFFF


def build(sfnt: bytes, t: dict[str, bytes]) -> bytes:
    n = len(t)
    power = 1
    while power * 2 <= n: power *= 2
    head = sfnt + struct.pack(">HHHH", n, power * 16, power.bit_length() - 1, n * 16 - power * 16)
    off, records, body = 12 + n * 16, b"", b""
    t["head"] = t["head"][:8] + b"\0\0\0\0" + t["head"][12:]
    for tag in sorted(t):
        b = t[tag]
        records += struct.pack(">4sIII", tag.encode("latin-1"), checksum(b), off + len(body), len(b))
        body += b + b"\0" * (-len(b) % 4)
    font = bytearray(head + records + body)
    for i in range(n):
        tag, _, o, _ = struct.unpack(">4sIII", font[12 + i * 16:28 + i * 16])
        if tag == b"head": struct.pack_into(">I", font, o + 8, (0xB1B0AFBA - checksum(bytes(font))) & 0xFFFFFFFF)
    return bytes(font)


def name_table(old: bytes, style: str) -> bytes:
    _, count, storage = struct.unpack(">HHH", old[:6])
    values = {}
    for i in range(count):
        plat, enc, lang, nid, length, off = struct.unpack(">6H", old[6 + i * 12:18 + i * 12])
        if plat == 3 and enc == 1 and lang == 0x409 and nid in KEEP:
            values[nid] = old[storage + off:storage + off + length].decode("utf-16-be")
    basic = style in ("Regular", "Bold")   # the classic family name may only group Regular and Bold
    values |= {1: "Allo" if basic else f"Allo {style}", 2: style if basic else "Regular", 3: f"Allo {style} static",
               4: "Allo" if style == "Regular" else f"Allo {style}", 6: f"Allo-{style}", 16: "Allo", 17: style}
    records, store = b"", b""
    for nid in sorted(values):
        b = values[nid].encode("utf-16-be")
        records += struct.pack(">6H", 3, 1, 0x409, nid, len(b), len(store))
        store += b
    return struct.pack(">HHH", 0, len(values), 6 + len(records)) + records + store


def main() -> None:
    source, licence = map(pathlib.Path, sys.argv[1:3])
    with tempfile.TemporaryDirectory() as tmp:
        for style, weight in CUTS:
            raw = pathlib.Path(tmp) / f"{style}.ttf"
            subprocess.run(["hb-subset", str(source), "--unicodes=*", "--layout-features=*", "--name-IDs=*", "--notdef-outline",
                            "--drop-tables+=STAT", f"--variations=opsz=14,wght={weight}", "-o", str(raw)], check=True)
            sfnt, t = tables(raw.read_bytes())
            t["name"] = name_table(t["name"], style)
            os2 = bytearray(t["OS/2"])
            struct.pack_into(">H", os2, 4, weight)
            selection = struct.unpack_from(">H", os2, 62)[0] & ~0x61          # clear italic, bold, regular
            struct.pack_into(">H", os2, 62, selection | {"Bold": 0x20, "Regular": 0x40}.get(style, 0))
            t["OS/2"] = bytes(os2)
            head = bytearray(t["head"])
            struct.pack_into(">H", head, 44, 1 if style == "Bold" else 0)     # macStyle
            t["head"] = bytes(head)
            for target in TARGETS: (target / f"Allo-{style}.ttf").write_bytes(build(sfnt, dict(t)))
    for target in TARGETS: shutil.copyfile(licence, target / "Allo-OFL.txt")


if __name__ == "__main__":
    main()
