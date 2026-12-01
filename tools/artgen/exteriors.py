"""Außenansicht jedes Schiffs ohne Innenräume: <sprite>_aussen.png neben dem Bordbild.

Gebraucht, wenn ein Schiff nur von außen zu sehen ist (fremde Schiffe in Ereignissen und Aufträgen).
Vorgehen je Schiff (Räume aus game/data/ships/*.json):
  1. Raumfläche samt Wänden (Räume + 2 px) maskieren.
  2. Die Maske mit der Rumpffarbe füllen: Mittel der grauen Rumpfpixel rundherum (Kontur, farbige
     Streifen und Lichter zählen nicht).
  3. Wenige große Platten (Längsfuge auf der Mittelachse, Querfugen alle drei Kacheln), dann auf die
     Palette.
  4. Aufbauten passend zum System darunter (PARTS): Geschützturm über den Waffen (Rohr zum Bug),
     Sensorschüssel, Schildemitter, Lüftungsgitter über Reaktor, Lebenserhaltung und Antrieb,
     Fensterreihe über dem Cockpit, Luken über Medbay und Modulen, Antennen über übrigen Räumen.

  python3 tools/artgen/exteriors.py    (schreibt game/assets/ships/*_aussen.png)
"""
import glob
import json
import os

import numpy as np
from PIL import Image

import pipeline as P

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GAME = os.path.join(ROOT, "game")
GROW = 3          # Wände liegen auf den Raumkanten (2 px), Türen und Schleusen ragen hinein
RING = 6          # Rumpffarbe aus diesem Streifen um die Maske (nur graue Pixel)


def room_mask(ship, w, h):
    mask = np.zeros((h, w), dtype=bool)
    t = int(ship.get("tile_size", 14))
    ox, oy = ship.get("grid_origin", [0, 0])
    for r in ship["rooms"]:
        sx, sy = r.get("size", [2, 2])
        x1, y1 = ox + r["pos"][0] * t - GROW, oy + r["pos"][1] * t - GROW
        x2, y2 = ox + (r["pos"][0] + sx) * t + GROW, oy + (r["pos"][1] + sy) * t + GROW
        mask[max(y1, 0):min(y2, h), max(x1, 0):min(x2, w)] = True
    return mask


def hull_fill(rgb, known, mask):
    """Rumpffarbe für die Maske: Mittel der grauen Rumpfpixel im Streifen um sie."""
    h, w = mask.shape
    ring = mask.copy()
    for _ in range(RING):
        p = np.pad(ring, 1)
        ring = ring | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
    src = ring & known
    base = rgb[src].mean(axis=0) if src.any() else np.array([142.0, 151.0, 164.0])
    ys, xs = np.nonzero(mask)
    out = rgb.copy()
    if not len(xs):
        return out
    out[ys, xs] = base  # flach: ein Verlauf zerfällt in der Palette in harte Diagonalen
    return out


def panels(rgb, mask, ship):
    """Wenige große Rumpfplatten: eine Längsfuge auf der Mittelachse und Querfugen alle drei Kacheln,
    je dunkle Linie mit heller Kante (nicht an den Räumen ausgerichtet)."""
    rgb = rgb.copy()
    ys, xs = np.nonzero(mask)
    if not len(xs):
        return rgb
    cy = int(round((ys.min() + ys.max()) / 2))
    step = 3 * int(ship.get("tile_size", 14)) + 1
    for y in range(mask.shape[0]):
        for x in range(mask.shape[1]):
            if not mask[y, x]:
                continue
            if y == cy or (x - xs.min()) % step == step // 2:
                rgb[y, x] *= 0.82
            elif y == cy + 1 or (x - xs.min()) % step == step // 2 + 1:
                rgb[y, x] *= 1.08
    return np.clip(rgb, 0, 255)


# --- Aufbauten (in Palettenfarben, auf die Rumpffläche gesetzt) -----------------------------------
C = {k: np.array(P.hex2rgb(v), dtype=np.float64) for k, v in {
    "out": "#0A0B16", "dark": "#2A2F3A", "mid": "#5A6370", "grey": "#8E97A4", "light": "#C4CAD3",
    "white": "#E6EAF0", "red": "#E24B4A", "amber": "#EF9F27", "blue": "#85B7EB", "deep": "#378ADD",
    "green": "#5DCAA5"}.items()}


def _px(rgb, mask, x, y, col):
    if 0 <= y < mask.shape[0] and 0 <= x < mask.shape[1] and mask[y, x]:
        rgb[y, x] = C[col]


def _rect(rgb, mask, x, y, w, h, col):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            _px(rgb, mask, xx, yy, col)


def _fits(mask, x, y, w, h):
    return 0 <= y and y + h <= mask.shape[0] and 0 <= x and x + w <= mask.shape[1] and mask[y:y + h, x:x + w].all()


def turret(rgb, mask, cx, cy, bow):
    """Geschützturm: runde Kuppel mit Rohr zum Bug."""
    for dy in range(-4, 5):
        for dx in range(-4, 5):
            d = dx * dx + dy * dy
            if d <= 16:
                _px(rgb, mask, cx + dx, cy + dy, "out" if d > 10 else ("light" if dx + dy < -2 else "grey"))
    _rect(rgb, mask, cx - 1, cy - 1, 2, 2, "dark")
    x0 = cx + 4 if bow > 0 else cx - 11
    _rect(rgb, mask, x0, cy - 1, 7, 2, "dark")
    _rect(rgb, mask, x0, cy - 1, 7, 1, "mid")


def dish(rgb, mask, cx, cy):
    """Sensorschüssel mit Empfänger in der Mitte."""
    for dy in range(-3, 4):
        for dx in range(-3, 4):
            d = dx * dx + dy * dy
            if d <= 10:
                _px(rgb, mask, cx + dx, cy + dy, "out" if d > 6 else ("white" if dx + dy < 0 else "light"))
    _px(rgb, mask, cx, cy, "deep")
    _px(rgb, mask, cx + 1, cy - 1, "blue")


def antenna(rgb, mask, cx, cy):
    """Antennenmast mit Fuß und rotem Licht an der Spitze."""
    _rect(rgb, mask, cx - 1, cy + 2, 3, 2, "mid")
    _rect(rgb, mask, cx, cy - 5, 1, 7, "light")
    _px(rgb, mask, cx, cy - 6, "red")
    _rect(rgb, mask, cx - 2, cy - 3, 5, 1, "grey")


def emitter(rgb, mask, cx, cy):
    """Schildemitter: kleine blaue Kuppel im Ring."""
    _rect(rgb, mask, cx - 3, cy - 3, 7, 7, "out")
    _rect(rgb, mask, cx - 2, cy - 2, 5, 5, "mid")
    _rect(rgb, mask, cx - 1, cy - 1, 3, 3, "deep")
    _px(rgb, mask, cx - 1, cy - 1, "blue")


def vent(rgb, mask, cx, cy):
    """Lüftungsgitter mit Lamellen."""
    _rect(rgb, mask, cx - 5, cy - 3, 10, 7, "out")
    _rect(rgb, mask, cx - 4, cy - 2, 8, 5, "dark")
    for k in range(3):
        _rect(rgb, mask, cx - 4, cy - 2 + 2 * k, 8, 1, "mid")


def hatch(rgb, mask, cx, cy):
    """Wartungsluke: Rahmen mit Griff und gelbem Warnpunkt."""
    _rect(rgb, mask, cx - 4, cy - 4, 8, 8, "out")
    _rect(rgb, mask, cx - 3, cy - 3, 6, 6, "grey")
    _rect(rgb, mask, cx - 3, cy - 3, 6, 1, "light")
    _rect(rgb, mask, cx - 3, cy - 3, 1, 6, "light")
    _rect(rgb, mask, cx - 1, cy, 3, 1, "dark")
    _px(rgb, mask, cx + 2, cy + 2, "amber")


def lights(rgb, mask, cx, cy):
    """Fensterreihe (Cockpit, Quartiere)."""
    for k in range(-2, 3):
        _rect(rgb, mask, cx + 3 * k - 1, cy, 2, 1, "blue")


# System im Raum darunter -> Aufbau; Größe (b, h) für die Prüfung, ob er ganz auf den Rumpf passt
PARTS = {
    "waffen": (turret, 20, 10), "sensoren": (dish, 8, 8), "schilde": (emitter, 8, 8),
    "reaktor": (vent, 11, 8), "lebenserhaltung": (vent, 11, 8), "antrieb": (vent, 11, 8),
    "cockpit": (lights, 14, 2), "medbay": (hatch, 9, 9), "teleporter": (hatch, 9, 9),
    "droiden": (hatch, 9, 9), "": (antenna, 6, 11),
}


def details(rgb, mask, ship):
    """Je Raum ein Aufbau passend zum System darunter, leicht versetzt; dazu eine Antenne."""
    rgb = rgb.copy()
    t = int(ship.get("tile_size", 14))
    ox, oy = ship.get("grid_origin", [0, 0])
    bow = -int(ship.get("engine_dir", -1))  # Bug liegt gegenüber den Triebwerken
    used = []
    for i, r in enumerate(ship["rooms"]):
        sx, sy = r.get("size", [2, 2])
        cx = ox + int((r["pos"][0] + sx / 2) * t)
        cy = oy + int((r["pos"][1] + sy / 2) * t)
        kind = r.get("system", "")
        fn, w, h = PARTS.get(kind, PARTS[""])
        jitter = ((i * 7) % 5 - 2, (i * 5) % 5 - 2)
        cx, cy = cx + jitter[0], cy + jitter[1]
        x0 = cx - w // 2 if fn is not turret else (cx - 4 if bow > 0 else cx - 15)
        if not _fits(mask, x0 - 1, cy - h // 2 - 1, w + 2, h + 2) or any(abs(cx - ux) < 10 and abs(cy - uy) < 10 for ux, uy in used):
            continue
        used.append((cx, cy))
        if fn is turret:
            turret(rgb, mask, cx, cy, bow)
        else:
            fn(rgb, mask, cx, cy)
    return rgb


def build(ship_json):
    ship = json.load(open(ship_json))
    sprite = ship["sprite"].replace("res://", GAME + "/")
    img = Image.open(sprite).convert("RGBA")
    a = np.asarray(img).astype(np.float64)
    rgb, alpha = a[..., :3], a[..., 3]
    h, w = alpha.shape
    opaque = alpha >= 255
    # Kontur am Außenrand (Nachbar durchsichtig) bleibt stehen
    p = np.pad(opaque, 1)
    edge = opaque & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:])
    mask = room_mask(ship, w, h) & opaque & ~edge
    lum = rgb @ np.array([0.299, 0.587, 0.114])
    sat = rgb.max(axis=2) - rgb.min(axis=2)
    known = opaque & ~mask & (lum > 60) & (sat < 40)  # nur grauer Rumpf, keine Kontur, Streifen, Lichter
    filled = hull_fill(rgb, known, mask)
    filled = panels(filled, mask, ship)
    q, _ = P.quantize(filled, np.full((h, w), 255.0))
    q = details(q.astype(np.float64), mask, ship)
    out = a.copy()
    out[..., :3][mask] = q[mask]
    path = sprite[:-4] + "_aussen.png"
    Image.fromarray(out.astype(np.uint8), "RGBA").save(path)
    return path


if __name__ == "__main__":
    for f in sorted(glob.glob(os.path.join(GAME, "data", "ships", "*.json"))):
        print(os.path.relpath(build(f), ROOT))
