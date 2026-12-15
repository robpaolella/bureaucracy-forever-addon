# Gives each shipped font its own name (#375). The static Archivo and Newsreader files were cut
# from variable fonts and all kept one family and PostScript name ("Archivo SemiBold",
# "Newsreader 16pt"); WoW Forever loaded only the first of each and drew nothing in the others.
# Rewrites name IDs 1 (family), 4 (full name) and 6 (PostScript name) of every name record, in
# place, and the checksums. Run from the repo root after make-media.sh: python3 -I spec/media/name-fonts.py
import struct

NAMES = {
    "Archivo-Regular": "Archivo Regular", "Archivo-Medium": "Archivo Medium",
    "Archivo-SemiBold": "Archivo SemiBold", "Newsreader-Regular": "Newsreader Regular",
    "Newsreader-SemiBold": "Newsreader SemiBold",
}


def checksum(data):
    data += b"\0" * (-len(data) % 4)
    return sum(struct.unpack(">%dI" % (len(data) // 4), data)) & 0xFFFFFFFF


def encode(text, platform):
    return text.encode("utf-16-be") if platform in (0, 3) else text.encode("mac_roman")


def rename(path, family):
    data = open(path, "rb").read()
    count = struct.unpack(">H", data[4:6])[0]
    tables = []
    for i in range(count):
        tag, _, offset, length = struct.unpack(">4sIII", data[12 + 16 * i:28 + 16 * i])
        tables.append([tag, data[offset:offset + length]])
    for table in tables:
        if table[0] != b"name":
            continue
        blob = table[1]
        n, string_offset = struct.unpack(">HH", blob[2:6])
        records, strings = [], b""
        for i in range(n):
            platform, enc, lang, nid, length, offset = struct.unpack(">6H", blob[6 + 12 * i:18 + 12 * i])
            raw = blob[string_offset + offset:string_offset + offset + length]
            words = {1: family, 4: family, 6: family.replace(" ", "-")}.get(nid)
            if words is not None:
                raw = encode(words, platform)
            records.append((platform, enc, lang, nid, len(raw), len(strings)))
            strings += raw
        head = struct.pack(">HHH", 0, n, 6 + 12 * n)
        table[1] = head + b"".join(struct.pack(">6H", *r) for r in records) + strings
    # Rebuild: directory, then each table padded to 4, head's adjustment recomputed.
    order = sorted(range(count), key=lambda i: tables[i][0])
    offset = 12 + 16 * count
    placed = {}
    for i in range(count):
        placed[i] = offset
        offset += len(tables[i][1]) + (-len(tables[i][1]) % 4)
    for table in tables:
        if table[0] == b"head":
            table[1] = table[1][:8] + b"\0\0\0\0" + table[1][12:]
    out = bytearray(data[:12])
    for i in order:
        tag, body = tables[i]
        out += struct.pack(">4sIII", tag, checksum(body), placed[i], len(body))
    for i in range(count):
        out += tables[i][1] + b"\0" * (-len(tables[i][1]) % 4)
    whole = struct.unpack(">I", struct.pack(">I", (0xB1B0AFBA - checksum(bytes(out))) & 0xFFFFFFFF))[0]
    for i in range(count):
        if tables[i][0] == b"head":
            out[placed[i] + 8:placed[i] + 12] = struct.pack(">I", whole)
    open(path, "wb").write(bytes(out))


for file, family in NAMES.items():
    rename("Media/Fonts/%s.ttf" % file, family)
