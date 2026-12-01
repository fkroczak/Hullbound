"""Außenansicht jedes Schiffs ohne Innenräume: <sprite>_aussen.png neben dem Bordbild.

Gebraucht, wenn ein Schiff nur von außen zu sehen ist (fremde Schiffe in Ereignissen und Aufträgen).
Vorgehen je Schiff (Räume aus game/data/ships/*.json):
  1. Raumfläche samt Wänden (Räume + 2 px) maskieren.
  2. Die Maske mit der Rumpffarbe füllen: Mittel der grauen Rumpfpixel rundherum (Kontur, farbige
     Streifen und Lichter zählen nicht), mit dem Licht-Verlauf der Bordbilder über die ganze Fläche.
  3. Plattenfugen auf einem festen Raster des ganzen Bildes (Mauerverband, nicht an den Räumen
     ausgerichtet) und ein paar Nieten, dann auf die Palette.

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
PLATE_H = 14      # Höhe einer Rumpfplatte
PLATE_W = 26      # Breite einer Rumpfplatte (jede zweite Reihe um ein Drittel versetzt)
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
    """Rumpffarbe für die Maske: Mittel der grauen Rumpfpixel im Streifen um sie, darüber ein Verlauf
    wie im Bordbild (Licht oben links, dunkler nach unten rechts) und ein sanfter Übergang zum Rand."""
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
    t = ((xs - xs.min()) + (ys - ys.min())) / max((xs.max() - xs.min()) + (ys.max() - ys.min()), 1)
    out[ys, xs] = base * (1.10 - 0.22 * t)[:, None]
    return out


def plates(rgb, mask):
    """Fugen im Mauerverband: dunkle Linie, darunter bzw. rechts eine helle Kante; Nieten an den Ecken."""
    rgb = rgb.copy()
    h, w = mask.shape
    dark, light = 0.80, 1.10
    for y in range(h):
        row = y // PLATE_H
        shift = (PLATE_W // 3) * (row % 3)
        for x in range(w):
            if not mask[y, x]:
                continue
            fy = y % PLATE_H
            fx = (x + shift) % PLATE_W
            if fy == 0 or fx == 0:
                rgb[y, x] *= dark
            elif fy == 1:
                rgb[y, x] *= light
            elif fy == 3 and fx in (3, PLATE_W - 3):
                rgb[y, x] *= dark  # Niete
    return np.clip(rgb, 0, 255)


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
    filled = plates(filled, mask)
    q, _ = P.quantize(filled, np.full((h, w), 255.0))
    out = a.copy()
    out[..., :3][mask] = q[mask]
    path = sprite[:-4] + "_aussen.png"
    Image.fromarray(out.astype(np.uint8), "RGBA").save(path)
    return path


if __name__ == "__main__":
    for f in sorted(glob.glob(os.path.join(GAME, "data", "ships", "*.json"))):
        print(os.path.relpath(build(f), ROOT))
