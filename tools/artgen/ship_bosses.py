"""Bossschiffe mit eigener Grafik statt eingefärbter Standardschiffe, Bug nach links (zum Spieler).

Die Raumaufteilung (Räume, Größen, Türen) kommt direkt aus dem Schiffs-JSON im Spiel
(game/data/ships/<id>.json), damit Sprite und Spiellogik nie auseinanderlaufen – auch geteilte
Räume wie Hangar (Hornisse) und Teleporter (Schleier, Schwerer Kutter) haben echte Wände.
Rumpf, Lackierung und Anbauten beschreibt je Schiff eine Funktion. `meta` liefert die Grafikpunkte
(Waffenmündung, Triebwerke, Schildblase), die build.py ins JSON zurückschreibt.

  rotzahn      – Kanonenboot der Piratenkönigin: Rammbug mit Zahnreihe, Drillingsturm, Kopfgeldmarken
  schleier     – Schmugglerkreuzer: dunkler Linsenrumpf, lange Tarnfeld-Schwingen, Teleporter-Emitter
  hornisse     – Träger: gelb-schwarzes Heck, Insektenflügel, Hangarschacht unten am Rumpf
  flaggschiff  – Flaggschiff der Jägerflotte: gestaffelter Rumpf, Kommandoturm, Faltkern-Ringe
  kutter_schwer – Schwerer Kutter: Piratenkutter mit Panzerplatten, zweiter Kanone, Teleporter
"""
import json, math, os
from shapely import affinity
from shapely.geometry import box, Polygon, Point
from shapely.ops import unary_union
from ship_enemies import poly_path

T = 14
M = 6
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SHIP_DATA = os.path.join(ROOT, "game", "data", "ships")


def load(ship_id):
    with open(os.path.join(SHIP_DATA, ship_id + ".json")) as f:
        return json.load(f)


def ellipse(cx, cy, rx, ry):
    return affinity.scale(Point(cx, cy).buffer(1, 48), rx, ry)


# ---------- Rumpfformen: liefern Teile, Lackflächen, Triebwerke, Kanzel, Mündung, Deko ----------

def hull_rotzahn(X0, Y0, GW, GH, W, H):
    gx2, gy2 = X0 + GW * T, Y0 + GH * T
    cy = Y0 + GH * T / 2
    body = box(X0 - M, Y0 + T - M, gx2 + M, gy2 + M).buffer(2, join_style=2)
    top = box(X0 + T - M, Y0 - M, gx2 + M, Y0 + T + M).buffer(1, join_style=2)
    prow = Polygon([(X0 - M + 2, Y0 + T - M + 2), (14, cy - 14), (4, cy - 3), (4, cy + 5), (12, gy2 - 6), (X0 - M + 2, gy2 + M)])
    turret = box(X0 + T - 2, Y0 - M - 9, X0 + 4 * T - 4, Y0 - M + 1).buffer(1.5, join_style=1)
    engine = box(gx2 + M - 2, Y0 + 2, gx2 + M + 6, gy2 - 2)
    keel = box(X0 + 6, gy2 + M, gx2 - 2, gy2 + M + 5)
    parts = [body, top, prow, turret, engine, keel]
    panels = [keel, Polygon([(X0 - M + 3, Y0 + T - M + 5), (16, cy - 11), (X0 - M + 3, cy - 8)])]
    engines = [(gx2 + M + 6, Y0 + T), (gx2 + M + 6, cy + 3), (gx2 + M + 6, gy2 - T * 0.6)]
    canopy = Polygon([(16, cy - 9), (X0 - M + 1, Y0 + T + 2), (X0 - 1, Y0 + T + 2), (X0 - 1, cy - 4), (13, cy - 4)])
    mount = (X0 - 4, Y0 - M - 4)
    d = []
    # Maul mit Zahnreihe am Bug
    d.append(f'<path d="M4,{cy + 1} L{X0 - M + 3},{cy - 1} L{X0 - M + 3},{cy + 4} L5,{cy + 3} Z" fill="#1A1E27"/>')
    for i in range(4):
        x = 7 + i * 4
        d.append(f'<path d="M{x},{cy - 0.5} l3,0 l-1.5,3 Z" fill="#E6EAF0"/>')
        d.append(f'<path d="M{x + 2},{cy + 3.5} l3,0 l-1.5,-3 Z" fill="#C4CAD3"/>')
    # Drillingsturm: drei Rohre nach vorn
    for k, oy in enumerate((-8, -5, -2)):
        y = Y0 - M + oy
        x1 = mount[0] + (0 if k == 1 else 5)
        d.append(f'<rect x="{x1}" y="{y - 1}" width="{X0 + T - x1}" height="2" fill="#2A2F3A"/>')
        d.append(f'<rect x="{x1}" y="{y - 1}" width="{X0 + T - x1}" height="0.8" fill="#A9B0BB"/>')
    d.append(f'<circle cx="{X0 + 2.5 * T - 2}" cy="{Y0 - M - 4}" r="3.5" fill="#A32D2D"/>')
    d.append(f'<circle cx="{X0 + 2.5 * T - 2}" cy="{Y0 - M - 4}" r="1.6" fill="#F7C1C1"/>')
    # Kopfgeldmarken unter dem Kiel
    for i, x in enumerate(range(X0 + 12, gx2 - 6, 11)):
        y = gy2 + M + 5
        d.append(f'<line x1="{x + 2}" y1="{y}" x2="{x + 2}" y2="{y + 2}" stroke="#5A6370"/>')
        d.append(f'<rect x="{x}" y="{y + 2}" width="5" height="{4 if i % 2 else 5}" fill="{"#FAC775" if i % 2 else "#EF9F27"}"/>')
        d.append(f'<rect x="{x + 1}" y="{y + 3}" width="1" height="1" fill="#4F2E05"/>')
    # Totenkopf-Emblem auf dem Bug
    sx, sy = X0 - M + 4, cy + 9
    d.append(f'<circle cx="{sx}" cy="{sy}" r="3.2" fill="#E6EAF0"/>'
             f'<rect x="{sx - 2}" y="{sy + 1.5}" width="4" height="2.5" fill="#E6EAF0"/>'
             f'<rect x="{sx - 1.8}" y="{sy - 1}" width="1.4" height="1.4" fill="#1A1E27"/>'
             f'<rect x="{sx + 0.4}" y="{sy - 1}" width="1.4" height="1.4" fill="#1A1E27"/>')
    return parts, panels, engines, canopy, mount, d, []


def hull_schleier(X0, Y0, GW, GH, W, H):
    gx2, gy2 = X0 + GW * T, Y0 + GH * T
    cy = Y0 + GH * T / 2
    body = box(X0 + T - M, Y0 - M, gx2 + M, gy2 + M).buffer(3, join_style=1)
    lens = ellipse((X0 + gx2) / 2 - 6, cy, (gx2 - X0) / 2 + 22, GH * T / 2 + 2)
    engine = box(gx2 + M - 2, Y0 + 6, gx2 + M + 6, gy2 - 6)
    wing_t = Polygon([(X0 + 2 * T, Y0 - M + 1), (gx2 - 4, Y0 - M + 1), (gx2 + M + 8, 2), (X0 + 4 * T + 6, 3)])
    wing_b = affinity.scale(wing_t, 1, -1, origin=(0, cy))
    parts = [body, lens, engine, wing_t, wing_b]
    panels = [wing_t, wing_b]
    engines = [(gx2 + M + 6, cy - 9), (gx2 + M + 6, cy), (gx2 + M + 6, cy + 9)]
    canopy = Polygon([(9, cy), (X0 - 2, cy - 6), (X0 + 3, cy - 6), (X0 + 3, cy + 6), (X0 - 2, cy + 6)])
    mount = (6, cy + 9)
    d = []
    # Tarnfeld-Emitter: violette Leisten auf den Schwingen
    for wing, sgn in ((wing_t, 1), (wing_b, -1)):
        x1, y1, x2, y2 = wing.bounds
        yy = (y1 + y2) / 2
        d.append(f'<path d="M{x1 + 14},{yy} L{x2 - 6},{yy - sgn * 2}" stroke="#A6A0EA" stroke-width="1.5"/>')
        for k in range(4):
            px = x1 + 18 + k * 9
            d.append(f'<rect x="{px}" y="{yy - 1.5}" width="2" height="3" fill="#CECBF6"/>')
    # Teleporter-Emitter unter dem Teleporterraum
    d.extend(teleporter_emitter(X0 + 5 * T, gy2 + M + 1))
    d.append(f'<path d="M{X0 + T},{cy} H{gx2 - 2}" stroke="#26215C" stroke-width="1" stroke-opacity="0.6"/>')
    return parts, panels, engines, canopy, mount, d, []


def hull_hornisse(X0, Y0, GW, GH, W, H):
    gx2, gy2 = X0 + GW * T, Y0 + GH * T
    cy = Y0 + GH * T / 2
    body = box(X0 + 2 * T - M, Y0 - M, gx2 + M, gy2 + M).buffer(2, join_style=2)
    head = Polygon([(3, cy), (X0, Y0 + T - M), (X0 + 2 * T, Y0 + T - M - 4), (X0 + 2 * T, gy2 - T + M + 4), (X0, gy2 - T + M)])
    engine = box(gx2 + M - 2, Y0 - 2, gx2 + M + 6, gy2 + 2)
    # Hangarschacht unten unter Spalte 4
    bay = box(X0 + 3 * T + 4, gy2 + M - 1, X0 + 5 * T + 2, gy2 + M + 9).buffer(1.5, join_style=2)
    wing_t = Polygon([(X0 + 2 * T + 2, Y0 - M), (X0 + 4 * T, Y0 - M), (gx2 + M, 3), (X0 + 4 * T - 6, 2)])
    wing_b = Polygon([(X0 + 2 * T - 2, gy2 + M), (X0 + 3 * T + 2, gy2 + M), (X0 + 3 * T - 2, H - 3), (X0 + 2 * T - 6, H - 6)])
    parts = [body, head, engine, bay, wing_t, wing_b]
    panels = [wing_t, wing_b]
    engines = [(gx2 + M + 6, Y0 + T * 0.5), (gx2 + M + 6, Y0 + T * 1.5), (gx2 + M + 6, gy2 - T * 1.5), (gx2 + M + 6, gy2 - T * 0.5)]
    canopy = Polygon([(9, cy), (X0 + 2, cy - 9), (X0 + 7, cy - 9), (X0 + 7, cy + 9), (X0 + 2, cy + 9)])
    mount = (5, cy + 7)
    d = []
    # Flügeladern
    for wing in (wing_t, wing_b):
        c = list(wing.exterior.coords)
        d.append(f'<path d="M{c[0][0] + 3},{(c[0][1] + c[2][1]) / 2} L{c[2][0] - 4},{c[2][1] + (3 if wing is wing_t else -3)}" stroke="#D3E6F8" stroke-width="0.8" stroke-opacity="0.8"/>')
    # Hangartor mit Warnstreifen
    bx1, by1, bx2, by2 = X0 + 3 * T + 6, gy2 + M + 2, X0 + 5 * T, gy2 + M + 7
    d.append(f'<rect x="{bx1}" y="{by1}" width="{bx2 - bx1}" height="{by2 - by1}" fill="#1A1E27"/>')
    for x in range(int(bx1) - 2, int(bx2), 4):
        d.append(f'<path d="M{x},{by2} l2,0 l3,-2 l-2,0 Z" fill="#FAC775"/>')
    d.append(f'<rect x="{bx1 + 3}" y="{by1 + 1}" width="{bx2 - bx1 - 6}" height="1" fill="#EF9F27"/>')
    return parts, panels, engines, canopy, mount, d, [stripes_clip(X0 + 4 * T + 2, Y0 - M - 2, gx2 + M + 6, gy2 + M + 2)]


def hull_flaggschiff(X0, Y0, GW, GH, W, H):
    gx2, gy2 = X0 + GW * T, Y0 + GH * T
    cy = Y0 + GH * T / 2
    body = box(X0 + T, Y0 - M, gx2 + M, gy2 + M).buffer(2, join_style=2)
    bow = Polygon([(2, cy), (X0 - 8, cy - 9), (X0 + T, Y0 + T - M), (X0 + T, gy2 - T + M), (X0 - 8, cy + 9)])
    collar = box(X0 + 2 * T - 6, Y0 - M - 5, X0 + 4 * T + 6, gy2 + M + 5).buffer(2, join_style=2)
    engine = box(gx2 + M - 2, Y0 - 4, gx2 + M + 7, gy2 + 4)
    wing_t = Polygon([(X0 + 3 * T, Y0 - M - 4), (gx2, Y0 - M - 2), (gx2 + M + 8, 3), (X0 + 4 * T + 6, 4)])
    wing_b = affinity.scale(wing_t, 1, -1, origin=(0, cy))
    tower = box(X0 + 2 * T + 4, Y0 - M - 11, X0 + 3 * T + 8, Y0 - M - 3).buffer(1.5, join_style=1)
    parts = [body, bow, collar, engine, wing_t, wing_b, tower]
    panels = [wing_t, wing_b]
    engines = [(gx2 + M + 7, Y0 + T * 0.5), (gx2 + M + 7, Y0 + T * 1.5), (gx2 + M + 7, gy2 - T * 1.5), (gx2 + M + 7, gy2 - T * 0.5)]
    canopy = Polygon([(10, cy), (X0 - 4, cy - 6), (X0 + 4, cy - 6), (X0 + 4, cy + 6), (X0 - 4, cy + 6)])
    mount = (5, cy + 8)
    d = []
    # Kommandoturm-Fenster
    tx = X0 + 2 * T + 7
    d.append(f'<rect x="{tx}" y="{Y0 - M - 9}" width="{T - 2}" height="2" fill="#85B7EB"/>')
    d.append(f'<rect x="{tx}" y="{Y0 - M - 9}" width="3" height="2" fill="#D3E6F8"/>')
    # Faltkern-Ringe oben und unten am Kragen
    for y in (Y0 - M - 1, gy2 + M + 1):
        cx = X0 + 4 * T + 1
        d.append(f'<circle cx="{cx}" cy="{y}" r="4.2" fill="#26215C"/>')
        d.append(f'<circle cx="{cx}" cy="{y}" r="3.2" fill="none" stroke="#A6A0EA" stroke-width="1.3"/>')
        d.append(f'<circle cx="{cx}" cy="{y}" r="1.2" fill="#CECBF6"/>')
    # Leitwerkskante am Bug
    d.append(f'<path d="M{X0 - 6},{cy - 8} L{X0 + T - 2},{Y0 + T - M + 1}" stroke="#E6EAF0" stroke-width="0.8"/>')
    d.append(f'<path d="M{X0 - 6},{cy + 8} L{X0 + T - 2},{gy2 - T + M - 1}" stroke="#2A2F3A" stroke-width="0.8"/>')
    return parts, panels, engines, canopy, mount, d, []


def hull_kutter_schwer(X0, Y0, GW, GH, W, H):
    gx2, gy2 = X0 + GW * T, Y0 + GH * T
    cy = Y0 + GH * T / 2
    body = box(X0 + 2 * T - M, Y0 - M, gx2 + M, gy2 + M).buffer(2, join_style=2)
    nose = Polygon([(3, cy), (X0 - 2, Y0 + T - 8), (X0 + 2 * T + 2, Y0 + T - M - 2),
                    (X0 + 2 * T + 2, Y0 + 3 * T + M + 2), (X0 - 2, Y0 + 3 * T + 8)])
    engine = box(gx2 + M - 2, Y0 + 4, gx2 + M + 6, gy2 - 4)
    fin_t = Polygon([(X0 + 3 * T, Y0 - M), (X0 + 5 * T, Y0 - M), (X0 + 6 * T + 4, Y0 - M - 5), (X0 + 4 * T, Y0 - M - 5)])
    fin_b = affinity.scale(fin_t, 1, -1, origin=(0, cy))
    # Panzerplatten an der Nase
    armor_t = Polygon([(X0 - 6, Y0 + T - 9), (X0 + 2 * T + 4, Y0 + T - M - 4), (X0 + 2 * T + 4, Y0 + T - M + 1), (X0, Y0 + T - 5)])
    armor_b = affinity.scale(armor_t, 1, -1, origin=(0, cy))
    parts = [body, nose, engine, fin_t, fin_b, armor_t, armor_b]
    panels = [fin_t, fin_b, armor_t, armor_b]
    engines = [(gx2 + M + 6, cy - 9), (gx2 + M + 6, cy), (gx2 + M + 6, cy + 9)]
    canopy = Polygon([(6, cy), (X0 - 2, cy - 7), (X0 + 1, cy - 7), (X0 + 1, cy + 7), (X0 - 2, cy + 7)])
    mount = (X0 - 10, gy2 - 1.5)
    d = []
    # zweite Kanone über der Nase
    d.append(f'<rect x="{X0 - 8}" y="{Y0 + 1}" width="{2 * T + 6}" height="3" fill="#2A2F3A"/>')
    d.append(f'<rect x="{X0 - 8}" y="{Y0 + 1}" width="{2 * T + 6}" height="1" fill="#8E97A4"/>')
    # Nieten auf den Panzerplatten
    for p in (armor_t, armor_b):
        x1, y1, x2, y2 = p.bounds
        for x in range(int(x1) + 6, int(x2) - 2, 6):
            d.append(f'<rect x="{x}" y="{(y1 + y2) / 2 - 0.5}" width="1" height="1" fill="#C4CAD3"/>')
    d.extend(teleporter_emitter(X0 + 5 * T, gy2 + M + 1))
    for (lx, ly, core, glow) in [(X0 + 5 * T - 8, Y0 - M - 4, "#F7C1C1", "#E24B4A"), (X0 + 5 * T - 8, gy2 + M + 3, "#E4F0D0", "#639922")]:
        d.append(f'<rect x="{lx - 1}" y="{ly}" width="4" height="2" fill="{glow}"/><rect x="{lx}" y="{ly}" width="2" height="2" fill="{core}"/>')
    return parts, panels, engines, canopy, mount, d, []


def teleporter_emitter(x, y):
    """Teleporter-Antenne außen am Rumpf: Schüssel mit türkisem Kern (zeigt, wer entern kann)."""
    return [f'<path d="M{x - 8},{y - 2} Q{x},{y + 9} {x + 8},{y - 2} Z" fill="#2A2F3A"/>',
            f'<path d="M{x - 6},{y - 1} Q{x},{y + 6.5} {x + 6},{y - 1}" fill="none" stroke="#5DCAA5" stroke-width="1.6"/>',
            f'<circle cx="{x}" cy="{y + 1.5}" r="2" fill="#DDF5EC"/>',
            f'<rect x="{x - 0.8}" y="{y + 3}" width="1.6" height="4" fill="#9FE1CB"/>']


def stripes_clip(x1, y1, x2, y2):
    """Gelb-schwarze Schrägstreifen auf dem Heck (nur innerhalb des Rumpfs)."""
    s = [f'<rect x="{x1}" y="{y1}" width="{x2 - x1}" height="{y2 - y1}" fill="#EF9F27"/>']
    for x in range(int(x1) - 40, int(x2) + 4, 9):
        s.append(f'<path d="M{x},{y2} L{x + 4},{y2} L{x + 4 + (y2 - y1) * 0.6},{y1} L{x + (y2 - y1) * 0.6},{y1} Z" fill="#1A1E27"/>')
    return "".join(s)


BOSSES = {
    # Datei-Name (ohne .png): Schiffs-JSON, Bildgröße, Rasterursprung, Rumpf, Farben
    "boss_rotzahn": {"json": ["boss_rotzahn"], "size": (128, 104), "origin": (30, 24), "hull_fn": hull_rotzahn,
                     "paint": ("#E24B4A", "#5E1919"), "glass": ("#FDE6BF", "#EF9F27", "#4F2E05"),
                     "hull": ("#A9B0BB", "#747D8A", "#2A2F3A"), "rim": "#C4CAD3", "stripe": ("#E24B4A", "#A32D2D")},
    "boss_schleier": {"json": ["boss_schleier"], "size": (136, 100), "origin": (26, 20), "hull_fn": hull_schleier,
                      "paint": ("#534AB7", "#26215C"), "glass": ("#CECBF6", "#7F77DD", "#26215C"),
                      "hull": ("#747D8A", "#424A56", "#1A1E27"), "rim": "#8E97A4", "stripe": None},
    "boss_hornisse": {"json": ["boss_hornisse"], "size": (136, 108), "origin": (24, 24), "hull_fn": hull_hornisse,
                      "paint": ("#85B7EB", "#378ADD"), "glass": ("#FDE6BF", "#EF9F27", "#4F2E05"),
                      "hull": ("#A9B0BB", "#5A6370", "#1A1E27"), "rim": "#C4CAD3", "stripe": ("#EF9F27", "#1A1E27")},
    "boss_flaggschiff": {"json": ["boss_flaggschiff"], "size": (150, 104), "origin": (30, 24), "hull_fn": hull_flaggschiff,
                         "paint": ("#378ADD", "#0E3A66"), "glass": ("#D3E6F8", "#378ADD", "#0E3A66"),
                         "hull": ("#E6EAF0", "#8E97A4", "#2A2F3A"), "rim": "#E6EAF0", "stripe": ("#85B7EB", "#185FA5")},
    "piraten_kutter_schwer": {"json": ["piraten_kutter_schwer"], "size": (116, 86), "origin": (18, 13), "hull_fn": hull_kutter_schwer,
                              "paint": ("#D85A30", "#8A3519"), "glass": ("#F7C1C1", "#E24B4A", "#5E1919"),
                              "hull": ("#A9B0BB", "#5A6370", "#2A2F3A"), "rim": "#C4CAD3", "stripe": ("#D85A30", "#8A3519")},
}


def _geometry(name):
    b = BOSSES[name]
    data = load(b["json"][0])
    W, H = b["size"]
    X0, Y0 = b["origin"]
    GW, GH = data["grid_size"]
    parts, panels, engines, canopy, mount, deco, under = b["hull_fn"](X0, Y0, GW, GH, W, H)
    hull = unary_union(parts)
    return data, hull, panels, engines, canopy, mount, deco, under


def meta(name):
    b = BOSSES[name]
    data, hull, _, engines, _, mount, _, _ = _geometry(name)
    x1, y1, x2, y2 = hull.bounds
    return {
        "sprite": f"res://assets/ships/{name}.png",
        "tile_size": T, "grid_origin": list(b["origin"]), "grid_size": data["grid_size"],
        "weapon_mount": [round(mount[0]), round(mount[1])],
        "engines": [[round(x) + 1, round(y)] for x, y in engines], "engine_dir": 1,
        "shield_ellipse": [round((x1 + x2) / 2), round((y1 + y2) / 2), round((x2 - x1) / 2 + 6), round((y2 - y1) / 2 + 6)],
    }


def build_svg(name):
    b = BOSSES[name]
    W, H = b["size"]
    X0, Y0 = b["origin"]
    data, hull, panels, engines, canopy, mount, deco, under = _geometry(name)
    GW, GH = data["grid_size"]
    gx2, gy2 = X0 + GW * T, Y0 + GH * T
    lt, md, dk = b["hull"]
    paint, paint_dk = b["paint"]
    g1, g2, g3 = b["glass"]
    hp = poly_path(hull)
    rim_light = hull.difference(affinity.translate(hull, 1.6, 1.6))
    rim_dark = hull.difference(affinity.translate(hull, -1.6, -1.6))
    cx1, cy1, cx2, cy2 = canopy.bounds
    defs = [
        f'<linearGradient id="hullG" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="{W}" y2="{H}">'
        f'<stop offset="0" stop-color="{lt}"/><stop offset="0.5" stop-color="{md}"/><stop offset="1" stop-color="{dk}"/></linearGradient>',
        f'<linearGradient id="glass" gradientUnits="userSpaceOnUse" x1="{cx1}" y1="{cy1}" x2="{cx2}" y2="{cy2}">'
        f'<stop offset="0" stop-color="{g1}"/><stop offset="0.4" stop-color="{g2}"/><stop offset="1" stop-color="{g3}"/></linearGradient>',
        f'<clipPath id="hullClip"><path d="{hp}"/></clipPath>',
    ]
    s = []
    for x, y in engines:  # Abgasfahnen
        s.append(f'<rect x="{x}" y="{y - 3}" width="5" height="6" fill="#D85A30" fill-opacity="0.6"/>')
        s.append(f'<rect x="{x}" y="{y - 2}" width="3" height="4" fill="#FAC775"/>')
    s.append(f'<path d="{hp}" fill="url(#hullG)"/>')
    for u in under:
        s.append(f'<g clip-path="url(#hullClip)">{u}</g>')
    s.append(f'<path d="{poly_path(rim_light)}" fill="{b["rim"]}"/>')
    s.append(f'<path d="{poly_path(rim_dark)}" fill="#1A1E27"/>')
    for p in panels:
        inner = p.intersection(hull).buffer(-1.2)
        if not inner.is_empty:
            s.append(f'<path d="{poly_path(inner)}" fill="{paint_dk}"/>')
            hi = inner.difference(affinity.translate(inner, 0, 1.2))
            if not hi.is_empty:
                s.append(f'<path d="{poly_path(hi)}" fill="{paint}"/>')
    if b["stripe"]:  # Lackstreifen oben und unten am Raumraster
        st, st_dk = b["stripe"]
        for x in range(X0 + 2 * T, gx2, 9):
            s.append(f'<path d="M{x},{Y0 - M + 1} l5,0 l-3,4 l-5,0 Z" fill="{st}"/>')
            s.append(f'<path d="M{x},{gy2 + M - 1} l5,0 l-3,-4 l-5,0 Z" fill="{st_dk}"/>')
    s.append(f'<path d="{poly_path(canopy)}" fill="url(#glass)"/>')
    s.append(f'<path d="M{cx1 + 3},{(cy1 + cy2) / 2 - 2} L{cx2 - 2},{cy1 + 1.5}" stroke="#FFFFFF" stroke-opacity="0.7" stroke-width="0.9"/>')
    mx, my = mount
    if name not in ("boss_rotzahn",):  # Rotzahn trägt ihr Rohr am Turm (Deko)
        s.append(f'<rect x="{mx}" y="{my - 1.5}" width="{X0 + T - mx}" height="3" fill="#2A2F3A"/>')
        s.append(f'<rect x="{mx}" y="{my - 1.5}" width="{X0 + T - mx}" height="1" fill="#8E97A4"/>')
    s.extend(deco)
    for x, y in engines:  # Düsen
        s.append(f'<rect x="{x - 5}" y="{y - 3}" width="5" height="6" fill="#2A2F3A"/>')
        s.append(f'<rect x="{x - 2}" y="{y - 2}" width="2" height="4" fill="#FDE6BF"/>')
    # Innenräume aus dem Schiffs-JSON
    rooms = []
    for r in data["rooms"]:
        c, rr = r["pos"]
        w, h = r.get("size", [2, 2])
        rooms.append((X0 + c * T, Y0 + rr * T, w, h))
    for x, y, w, h in rooms:
        for i in range(w):
            for j in range(h):
                f = "#2B3249" if (i + j) % 2 == 0 else "#20263A"
                s.append(f'<rect x="{x + i * T}" y="{y + j * T}" width="{T}" height="{T}" fill="{f}"/>')
    for x, y, w, h in rooms:
        s.append(f'<rect x="{x}" y="{y}" width="{w * T}" height="{h * T}" fill="none" stroke="#0A0B16" stroke-width="2"/>')
    for a, bb in data.get("doors", []):
        if a[0] != bb[0]:
            x, y = X0 + max(a[0], bb[0]) * T, Y0 + a[1] * T + T / 2
            s.append(f'<rect x="{x - 1}" y="{y - 3}" width="2" height="6" fill="#A9B0BB"/>')
        else:
            x, y = X0 + a[0] * T + T / 2, Y0 + max(a[1], bb[1]) * T
            s.append(f'<rect x="{x - 3}" y="{y - 1}" width="6" height="2" fill="#A9B0BB"/>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">'
            f'<defs>{"".join(defs)}</defs>{"".join(s)}</svg>')
