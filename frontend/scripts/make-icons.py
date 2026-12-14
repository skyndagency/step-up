"""Génère les icônes de l'application installable (PWA) à partir du logo STEP-Up, sans dépendance.

    python frontend/scripts/make-icons.py

Logo (viewBox 120) : quatre barres montantes et la flèche jaune. Sortie dans frontend/public/icons/ :
icon-192/512 (coins arrondis), icon-maskable-192/512 (fond plein, logo dans la zone sûre de 80 %),
apple-touch-icon (180 px, fond plein : iOS arrondit lui-même). Lissage par sur-échantillonnage 4×4.
"""
import os
import struct
import zlib

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "public", "icons")
BG = (6, 27, 49)  # #061b31 (encre DESIGN.md)
BARS = [(8, 82, 22, 30, (232, 238, 246)), (36, 62, 22, 50, (232, 238, 246)), (64, 42, 22, 70, (31, 122, 224)), (92, 34, 22, 78, (247, 201, 24))]
ARROW = ((103, 6), (118, 28), (88, 28), (247, 201, 24))
SS = 4


def in_rrect(x, y, x0, y0, w, h, r):
    if x < x0 or y < y0 or x > x0 + w or y > y0 + h:
        return False
    cx = min(max(x, x0 + r), x0 + w - r)
    cy = min(max(y, y0 + r), y0 + h - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r


def in_tri(x, y, a, b, c):
    def s(p, q, r):
        return (p[0] - r[0]) * (q[1] - r[1]) - (q[0] - r[0]) * (p[1] - r[1])
    d1, d2, d3 = s((x, y), a, b), s((x, y), b, c), s((x, y), c, a)
    return not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0))


def render(size, bleed, scale):
    k = size * scale / 120
    ox = (size - 120 * k) / 2
    oy = (size - 106 * k) / 2 - 6 * k  # logo de y=6 à y=112, centré
    radius = size * 0.22
    rows = []
    for py in range(size):
        row = bytearray([0])
        for px in range(size):
            acc = [0, 0, 0, 0]
            for sy in range(SS):
                for sx in range(SS):
                    x, y = px + (sx + .5) / SS, py + (sy + .5) / SS
                    if not bleed and not in_rrect(x, y, 0, 0, size, size, radius):
                        continue
                    col = BG
                    lx, ly = (x - ox) / k, (y - oy) / k
                    for bx, by, bw, bh, c in BARS:
                        if in_rrect(lx, ly, bx, by, bw, bh, 3):
                            col = c
                    if in_tri(lx, ly, *ARROW[:3]):
                        col = ARROW[3]
                    acc[0] += col[0]; acc[1] += col[1]; acc[2] += col[2]; acc[3] += 255
            n = SS * SS
            a = acc[3] / n
            if a:
                f = 255 / acc[3]
                row += bytes([round(acc[0] * f), round(acc[1] * f), round(acc[2] * f), round(a)])
            else:
                row += b"\0\0\0\0"
        rows.append(bytes(row))
    return rows


def png(path, size, rows):
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(data)


if __name__ == "__main__":
    for name, size, bleed, scale in [
        ("icon-192", 192, False, .62), ("icon-512", 512, False, .62),
        ("icon-maskable-192", 192, True, .5), ("icon-maskable-512", 512, True, .5),
        ("apple-touch-icon", 180, True, .6),
    ]:
        p = os.path.join(OUT, name + ".png")
        png(p, size, render(size, bleed, scale))
        print(name, size, os.path.getsize(p), "octets")
