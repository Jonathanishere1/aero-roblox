# Reads character widths from the fonts that come with Roblox Studio, so that the offline layout check breaks lines where Roblox would.
import json, struct, sys
D = "/Applications/RobloxStudio.app/Contents/Resources/content/fonts/"
def widths(path):
    b = open(path, "rb").read(); n = struct.unpack(">H", b[4:6])[0]; t = {}
    for i in range(n):
        tag, _, off, ln = struct.unpack(">4sIII", b[12 + i * 16:28 + i * 16]); t[tag.decode()] = off
    upm = struct.unpack(">H", b[t["head"] + 18:t["head"] + 20])[0]; k = struct.unpack(">H", b[t["hhea"] + 34:t["hhea"] + 36])[0]
    asc, desc, gap = struct.unpack(">hhh", b[t["hhea"] + 4:t["hhea"] + 10])
    adv = lambda g: struct.unpack(">H", b[t["hmtx"] + 4 * min(g, k - 1):t["hmtx"] + 4 * min(g, k - 1) + 2])[0]
    c = t["cmap"]; out = {}
    for i in range(struct.unpack(">H", b[c + 2:c + 4])[0]):
        p, e, o = struct.unpack(">HHI", b[c + 4 + i * 8:c + 12 + i * 8]); s = c + o
        if struct.unpack(">H", b[s:s + 2])[0] != 4: continue
        sc = struct.unpack(">H", b[s + 6:s + 8])[0] // 2; rd = lambda at, m: struct.unpack(f">{sc}{m}", b[at:at + 2 * sc])
        end, start, delta = rd(s + 14, "H"), rd(s + 16 + 2 * sc, "H"), rd(s + 16 + 4 * sc, "h"); ro = s + 16 + 6 * sc; rng = rd(ro, "H")
        for ch in list(range(32, 127)) + [0xb1, 0xb0, 0xb2, 0xb7, 0xd7, 0x2212, 0x2013, 0x2019]:
            for q in range(sc):
                if start[q] <= ch <= end[q]:
                    g = (ch + delta[q]) % 65536 if rng[q] == 0 else struct.unpack(">H", b[ro + 2 * q + rng[q] + 2 * (ch - start[q]):][:2])[0]
                    if rng[q] and g: g = (g + delta[q]) % 65536
                    if g: out[str(ch)] = round(adv(g) / upm, 4)
        break
    return {"w": out, "line": round((asc - desc + gap) / upm, 4)}
json.dump({"text": widths(D + "TitilliumWeb-Regular.ttf"), "bold": widths(D + "TitilliumWeb-Bold.ttf"), "mono": widths(D + "RobotoMono-Regular.ttf")}, open(sys.argv[1], "w"))
