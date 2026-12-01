"""Kleine Objekte: Jäger-Drohne (Kampf) und Planetenkacheln (Außeneinsatz).

Drohne: SVG durch die Pixel-Pipeline (Palette, Kontur, Schatten), Bug nach links.
Planetenkacheln: direkt Pixel für Pixel in Palettenfarben gesetzt, 14 x 14 je Zelle, Atlas
game/assets/ui/planet_tiles.png. Zeilen (siehe ROWS): Objekte, Wrackwände, Kapselwände, Gas
(Zeilen 3 und 4: je Frame ein Block aus 2 x 2 Kacheln, damit das Muster nicht im Kachelraster wiederholt).
Wände sind Autotiles: Spalte = Nachbarmaske (1 = oben, 2 = rechts, 4 = unten, 8 = links ist
ebenfalls Wand), damit zusammenhängende Wände als durchgehende Platten erscheinen.
"""
import math
import numpy as np
from PIL import Image

TS = 14
DRONE_SIZE = (20, 14)


def drone_svg():
    W, H = DRONE_SIZE
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">'
            '<defs><linearGradient id="b" x1="0" y1="0" x2="0" y2="1">'
            '<stop offset="0" stop-color="#FAC775"/><stop offset="0.6" stop-color="#EF9F27"/><stop offset="1" stop-color="#854F0B"/></linearGradient></defs>'
            # Flügel
            '<path d="M8,6 L13,1.5 L16,1.5 L14,6 Z" fill="#5A6370"/>'
            '<path d="M8,8 L13,12.5 L16,12.5 L14,8 Z" fill="#2A2F3A"/>'
            '<path d="M10,5 L13.5,2 L15,2" stroke="#A9B0BB" stroke-width="0.8" fill="none"/>'
            # Rumpf mit Streifen
            '<path d="M2,7 L7,4 L16,4.5 L18,7 L16,9.5 L7,10 Z" fill="url(#b)"/>'
            '<rect x="10" y="4.3" width="1.6" height="5.4" fill="#1A1E27"/>'
            '<rect x="13" y="4.4" width="1.6" height="5.2" fill="#1A1E27"/>'
            # rotes Auge vorn
            '<path d="M3,7 L6,5.6 L7.4,7 L6,8.4 Z" fill="#E24B4A"/>'
            '<rect x="4.6" y="6.4" width="1.2" height="1.2" fill="#F7C1C1"/>'
            # Düse
            '<rect x="17" y="6" width="2.5" height="2" fill="#FDE6BF"/>'
            '</svg>')


# ---------- Planetenkacheln ----------

def hx(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) + (255,)


OUT = hx("#0A0B16")
ROWS = ["objekte", "wrack", "kapsel", "gas", "gas"]
OBJECTS = ["kiste", "kiste_offen", "kristall0", "kristall1", "kristall2"]
GAS_FRAMES = 4


class Canvas:
    def __init__(self, w=TS, h=TS):
        self.a = np.zeros((h, w, 4), dtype=np.uint8)

    def px(self, x, y, c):
        if 0 <= x < self.a.shape[1] and 0 <= y < self.a.shape[0]:
            self.a[y, x] = c

    def rect(self, x, y, w, h, c):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.px(xx, yy, c)

    def outline(self):
        """1-px-Kontur außen um alles Deckende (4er-Nachbarschaft)."""
        op = self.a[..., 3] > 0
        ring = np.zeros_like(op)
        ring[1:] |= op[:-1]
        ring[:-1] |= op[1:]
        ring[:, 1:] |= op[:, :-1]
        ring[:, :-1] |= op[:, 1:]
        ring &= ~op
        self.a[ring] = OUT

    def image(self):
        return Image.fromarray(self.a, "RGBA")


def crate(open_=False):
    """Bergungskiste: Metallkiste mit oranger Kante und Verschluss (offen: leer, Deckel hoch)."""
    c = Canvas()
    if open_:
        c.rect(2, 6, 10, 6, hx("#5A6370"))
        c.rect(3, 7, 8, 4, hx("#1A1E27"))
        c.rect(2, 2, 10, 3, hx("#8E97A4"))
        c.rect(2, 2, 10, 1, hx("#C4CAD3"))
        c.rect(2, 4, 10, 1, hx("#EF9F27"))
    else:
        c.rect(2, 3, 10, 9, hx("#747D8A"))
        c.rect(2, 3, 10, 2, hx("#A9B0BB"))
        c.rect(2, 3, 10, 1, hx("#C4CAD3"))
        c.rect(2, 10, 10, 2, hx("#424A56"))
        for x in (2, 11):  # Kantenschutz
            c.rect(x, 3, 1, 9, hx("#EF9F27"))
        c.rect(3, 6, 8, 1, hx("#5A6370"))
        c.rect(6, 6, 2, 3, hx("#FAC775"))  # Verschluss
        c.px(6, 8, hx("#854F0B"))
        c.px(7, 8, hx("#854F0B"))
        c.px(4, 8, hx("#85B7EB"))  # Statuslicht
    c.outline()
    return c.image()


def crystal(variant):
    """Kristallader: Felsbrocken, aus dem violette Kristallspitzen wachsen."""
    rng = np.random.default_rng(7 + variant)
    c = Canvas()
    # Felssockel
    for y in range(8, 13):
        w = 12 - abs(10 - y)
        x0 = 1 + (12 - w) // 2 + (variant - 1)
        c.rect(max(0, x0), y, w, 1, hx("#424A56"))
    c.rect(2 + variant, 8, 5, 1, hx("#747D8A"))
    c.rect(3, 12, 8, 1, hx("#2A2F3A"))
    # Kristalle: (x, Höhe, Breite)
    sets = [[(2, 6, 2), (5, 9, 3), (9, 5, 2)], [(3, 8, 3), (7, 6, 2), (10, 4, 2)], [(1, 4, 2), (4, 7, 2), (7, 10, 3)]]
    for x, h, w in sets[variant]:
        top = 10 - h
        for k in range(h):
            y = top + k
            ww = w if k > 0 else 1
            for i in range(ww):
                col = "#7F77DD"
                if i == 0:
                    col = "#CECBF6" if k < h - 2 else "#A6A0EA"
                elif i == ww - 1 and ww > 1:
                    col = "#534AB7"
                c.px(x + i + (0 if k > 0 else ww // 2), y, hx(col))
        c.px(x, top + 1, hx("#FFFFFF"))
    c.outline()
    return c.image()


def wall(mask, kind):
    """Wandplatte; mask: Nachbarn, die ebenfalls Wand sind (1 oben, 2 rechts, 4 unten, 8 links).
    wrack: rostiger Stahl mit Rissen; kapsel: helle Rettungskapsel mit orangem Warnband."""
    if kind == "wrack":
        base, hi, lo, edge, rust = "#5A6370", "#8E97A4", "#2A2F3A", "#1A1E27", "#7F4C1E"
    else:
        base, hi, lo, edge, rust = "#C4CAD3", "#E6EAF0", "#747D8A", "#424A56", "#EF9F27"
    c = Canvas()
    c.rect(0, 0, TS, TS, hx(base))
    up, right, down, left = (mask & 1), (mask & 2), (mask & 4), (mask & 8)
    # Kanten nur, wo keine Nachbarwand anschließt
    if not up:
        c.rect(0, 0, TS, 2, hx(hi))
        c.rect(0, 0, TS, 1, hx(edge))
    if not down:
        c.rect(0, TS - 3, TS, 3, hx(lo))
        c.rect(0, TS - 1, TS, 1, hx(edge))
    if not left:
        c.rect(0, 0, 1, TS, hx(edge))
        c.rect(1, 1 if not up else 0, 1, TS - (4 if not down else 0) - (1 if not up else 0), hx(hi))
    if not right:
        c.rect(TS - 2, 0, 2, TS, hx(lo))
        c.rect(TS - 1, 0, 1, TS, hx(edge))
    if kind == "wrack":
        # Nieten, Rost und ein Riss (je Maske etwas anders)
        for x, y in ((3, 4), (10, 4)):
            c.px(x, y, hx(lo))
            c.px(x, y - 1, hx(hi))
        c.rect(4 + mask % 5, 8, 3, 2, hx(rust))
        c.px(5 + mask % 5, 7, hx("#B07A3C"))
        cx = 2 + (mask * 3) % 9
        for k, y in enumerate(range(5, 10)):
            c.px(cx + (k % 2), y, hx(edge))
    else:
        # Warnband quer über die Kapsel, Fensterbullauge auf Platten ohne Nachbarn oben
        for x in range(TS):
            if (x // 2) % 2 == 0:
                c.px(x, 6, hx(rust))
                c.px(x, 7, hx(rust))
            else:
                c.px(x, 6, hx("#1A1E27"))
                c.px(x, 7, hx("#1A1E27"))
        if not up and (left or right):
            c.rect(5, 2, 4, 3, hx("#185FA5"))
            c.px(5, 2, hx("#85B7EB"))
        c.px(3, 10, hx(lo))
        c.px(10, 10, hx(lo))
    return c.image()


def gas(frame):
    """Giftgas-Schleier, 2 x 2 Kacheln groß: nahtlos kachelbar (Perioden teilen 28), vier Dichten,
    wabert über die Frames."""
    n_px = 2 * TS
    a = np.zeros((n_px, n_px, 4), dtype=np.uint8)
    ph = frame / GAS_FRAMES * 2 * math.pi
    for y in range(n_px):
        for x in range(n_px):
            u, v = 2 * math.pi * x / n_px, 2 * math.pi * y / n_px
            n = (math.sin(u + ph) + math.sin(v * 2 - ph) * 0.7 + math.sin(u + v + ph * 2) * 0.6
                 + math.sin(u * 2 - v + 1.3) * 0.5)
            if n > 1.15:
                a[y, x] = hx("#C0DD97")[:3] + (200,)
            elif n > 0.25:
                a[y, x] = hx("#639922")[:3] + (150,)
            elif n > -0.6:
                a[y, x] = hx("#3B6D11")[:3] + (110,)
            else:
                a[y, x] = hx("#22400A")[:3] + (80,)
    return Image.fromarray(a, "RGBA")


def planet_atlas():
    cols = max(len(OBJECTS), 16, GAS_FRAMES * 2)
    img = Image.new("RGBA", (cols * TS, len(ROWS) * TS), (0, 0, 0, 0))
    objs = [crate(), crate(True)] + [crystal(v) for v in range(3)]
    for i, o in enumerate(objs):
        img.alpha_composite(o, (i * TS, 0))
    for row, kind in ((1, "wrack"), (2, "kapsel")):
        for mask in range(16):
            img.alpha_composite(wall(mask, kind), (mask * TS, row * TS))
    for f in range(GAS_FRAMES):
        img.alpha_composite(gas(f), (f * 2 * TS, 3 * TS))
    return img
