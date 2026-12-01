"""Landungsshuttle des Frachters (Draufsicht, Bug nach rechts): das Beiboot aus der Shuttlebucht,
etwas größer und mit Landestützen. Auf Planeten steht es am Landeplatz; der Frachter bleibt im Orbit.

  python3 tools/artgen/shuttle.py   (schreibt game/assets/ships/shuttle.png)
"""
import os

from shapely.geometry import Polygon
from shapely import affinity

import pipeline as P

W, H = 44, 26
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def poly_path(p):
    pts = list(p.exterior.coords)
    return "M" + " L".join(f"{x:.2f},{y:.2f}" for x, y in pts) + " Z"


def build_svg():
    cx, cy = 22, 12.5
    body = Polygon([(cx - 19, cy), (cx - 14, cy - 8), (cx + 11, cy - 9), (cx + 17, cy - 5),
                    (cx + 19, cy), (cx + 17, cy + 5), (cx + 11, cy + 9), (cx - 14, cy + 8)])
    s = ['<defs><linearGradient id="hull" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="30" y2="26">'
         '<stop offset="0" stop-color="#E6EAF0"/><stop offset="0.55" stop-color="#C4CAD3"/>'
         '<stop offset="1" stop-color="#8E97A4"/></linearGradient>'
         '<linearGradient id="glass" gradientUnits="userSpaceOnUse" x1="32" y1="7" x2="42" y2="18">'
         '<stop offset="0" stop-color="#85B7EB"/><stop offset="0.5" stop-color="#378ADD"/>'
         '<stop offset="1" stop-color="#0E3A66"/></linearGradient></defs>']
    # Landestützen (unter dem Rumpf, ragen seitlich heraus)
    for (x, y) in [(cx - 9, cy - 11), (cx - 9, cy + 9), (cx + 8, cy - 11), (cx + 8, cy + 9)]:
        s.append(f'<rect x="{x}" y="{y}" width="3" height="2" fill="#5A6370"/>')
    # Triebwerke hinten
    for oy in (-4, 2):
        s.append(f'<rect x="{cx - 21}" y="{cy + oy}" width="4" height="3" fill="#2A2F3A"/>'
                 f'<rect x="{cx - 21}" y="{cy + oy}" width="1" height="3" fill="#85B7EB"/>')
    s.append(f'<path d="{poly_path(body)}" fill="url(#hull)"/>')
    s.append(f'<path d="{poly_path(body.difference(affinity.translate(body, -1.2, -1.2)))}" fill="#747D8A"/>')
    # Blauer Streifen und Ladeluke
    s.append(f'<rect x="{cx - 10}" y="{cy - 1}" width="18" height="2" fill="#378ADD"/>')
    s.append(f'<rect x="{cx - 9}" y="{cy - 6}" width="9" height="3" fill="#8E97A4"/>'
             f'<rect x="{cx - 9}" y="{cy - 6}" width="9" height="1" fill="#5A6370"/>')
    s.append(f'<rect x="{cx - 9}" y="{cy + 4}" width="9" height="3" fill="#8E97A4"/>'
             f'<rect x="{cx - 9}" y="{cy + 4}" width="9" height="1" fill="#5A6370"/>')
    # Cockpitkanzel
    canopy = Polygon([(cx + 10, cy - 6), (cx + 15, cy - 4), (cx + 17, cy), (cx + 15, cy + 4), (cx + 10, cy + 6)])
    s.append(f'<path d="{poly_path(canopy)}" fill="url(#glass)"/>')
    s.append(f'<path d="M{cx + 11},{cy - 4} L{cx + 14},{cy - 3}" stroke="#D3E6F8" stroke-width="1"/>')
    # Positionsleuchten
    s.append(f'<rect x="{cx + 2}" y="{cy - 9}" width="2" height="1" fill="#E24B4A"/>'
             f'<rect x="{cx + 2}" y="{cy + 8}" width="2" height="1" fill="#639922"/>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">'
            f'{"".join(s)}</svg>')


if __name__ == "__main__":
    img = P.process(build_svg(), W, H, 2)
    out = os.path.join(ROOT, "game", "assets", "ships", "shuttle.png")
    img.save(out)
    print(os.path.relpath(out, ROOT))
