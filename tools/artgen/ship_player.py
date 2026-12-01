"""Weitere Schiffe für den Spieler (Bug nach rechts), mit eigenem Grundriss.

Gebaut mit dem Generator der Gegnerschiffe (ship_enemies: Rumpfformen, Räume, Türen), aber
gespiegelt, in den Farben des Frachters und mit Raumsymbolen. Grundrisse werden wie bei den
Gegnern in Lage "Bug links" beschrieben und beim Bauen gespiegelt; Erweiterungsräume (id
erweiterung_*) bekommen das Gitter mit „+“ wie beim Frachter.

  korvette  – Späherkorvette: schlanker Pfeil, großer Antrieb, wenig Platz (1 Erweiterung)
  schlepper – Bergungsschlepper: breiter Kasten, viel Platz (3 Erweiterungen), dicke Hülle

  python3 tools/artgen/ship_player.py
schreibt game/assets/ships/<id>.png und game/data/ships/<id>.json (Werte siehe STATS).
"""
import json
import os

from shapely import affinity

import pipeline as P
import ship_enemies as SE
from icons import icon_svg

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
T = SE.T

PLAYER_COLORS = {
    "paint": ("#378ADD", "#185FA5"), "glass": ("#85B7EB", "#378ADD", "#0E3A66"),
    "hull": ("#C4CAD3", "#8E97A4", "#5A6370"),
}

SHIPS = {
    "korvette": dict(PLAYER_COLORS, **{
        "size": (138, 96), "origin": (22, 20), "grid": (7, 4), "shape": "pfeil",
        "rooms": [  # (id, Name, System, Spalte, Zeile, Breite, Höhe, Konsole) in Lage "Bug links"
            ("cockpit", "Cockpit", "cockpit", 0, 1, 1, 2, (0, 1)),
            ("waffen", "Waffen", "waffen", 1, 0, 2, 2, (1, 0)),
            ("schilde", "Schilde", "schilde", 1, 2, 2, 2, (1, 3)),
            ("sensoren", "Sensoren", "sensoren", 3, 0, 1, 1, (3, 0)),
            ("reaktor", "Reaktor", "reaktor", 3, 1, 1, 2, None),
            ("medbay", "Medbay", "medbay", 3, 3, 1, 1, None),
            ("lebenserhaltung", "Lebenserhaltung", "lebenserhaltung", 4, 0, 1, 2, None),
            ("erweiterung_1", "Erweiterung 1", "", 4, 2, 1, 2, None),
            ("antrieb", "Antrieb", "antrieb", 5, 0, 2, 4, (6, 1)),
        ],
        "doors": [((0, 1), (1, 1)), ((0, 2), (1, 2)), ((1, 1), (1, 2)), ((2, 0), (3, 0)), ((2, 1), (3, 1)),
                  ((2, 2), (3, 2)), ((2, 3), (3, 3)), ((3, 0), (4, 0)), ((3, 1), (4, 1)), ((3, 2), (4, 2)),
                  ((3, 3), (4, 3)), ((4, 1), (4, 2)), ((4, 0), (5, 0)), ((4, 1), (5, 1)), ((4, 2), (5, 2))],
        "airlocks": [((4, 3), (0, 1)), ((1, 0), (0, -1))],
    }),
    "schlepper": dict(PLAYER_COLORS, **{
        "size": (122, 106), "origin": (24, 18), "grid": (6, 5), "shape": "kasten",
        "rooms": [
            ("cockpit", "Cockpit", "cockpit", 0, 1, 1, 3, (0, 2)),
            ("erweiterung_3", "Erweiterung 3", "", 0, 4, 1, 1, None),
            ("waffen", "Waffen", "waffen", 1, 0, 2, 1, (1, 0)),
            ("erweiterung_1", "Erweiterung 1", "", 3, 0, 2, 1, None),
            ("sensoren", "Sensoren", "sensoren", 5, 0, 1, 1, (5, 0)),
            ("schilde", "Schilde", "schilde", 1, 1, 2, 2, (1, 1)),
            ("reaktor", "Reaktor", "reaktor", 3, 1, 1, 2, None),
            ("medbay", "Medbay", "medbay", 4, 1, 2, 2, None),
            ("lebenserhaltung", "Lebenserhaltung", "lebenserhaltung", 1, 3, 2, 2, None),
            ("erweiterung_2", "Erweiterung 2", "", 3, 3, 1, 2, None),
            ("antrieb", "Antrieb", "antrieb", 4, 3, 2, 2, (5, 3)),
        ],
        "doors": [((0, 1), (1, 1)), ((0, 2), (1, 2)), ((0, 3), (0, 4)), ((0, 4), (1, 4)), ((1, 0), (1, 1)),
                  ((2, 0), (3, 0)), ((4, 0), (5, 0)), ((3, 0), (3, 1)), ((5, 0), (5, 1)), ((2, 1), (3, 1)),
                  ((3, 2), (4, 2)), ((1, 2), (1, 3)), ((3, 2), (3, 3)), ((2, 3), (3, 3)), ((3, 4), (4, 4)),
                  ((4, 2), (4, 3))],
        "airlocks": [((1, 4), (0, 1)), ((3, 0), (0, -1))],
    }),
}

# Werte für das Schiffs-JSON (wie data/ships/mensch_frachter.json)
STATS = {
    "korvette": {
        "name": "Späherkorvette", "role": "Dein Schiff",
        "description": "Ein schlanker Aufklärer der Grenzflotte: großer Antrieb und gute Sensoren, aber wenig Platz an Bord und nur ein Erweiterungsraum. Wer ausweicht, muss nicht einstecken.",
        "hull": 24, "reactor": 8, "shield_recharge": 2.6,
        "systems": {"schilde": 2, "waffen": 3, "antrieb": 3, "sensoren": 2, "medbay": 1, "lebenserhaltung": 1, "cockpit": 1},
        "power": {"lebenserhaltung": 1, "schilde": 2, "antrieb": 2, "sensoren": 1},
        "weapons": ["pulslaser", "bordkanone"], "weapons_powered": 2, "weapon_slots": 3,
    },
    "schlepper": {
        "name": "Bergungsschlepper", "role": "Dein Schiff",
        "description": "Ein bulliger Schlepper der Bergungsgilde mit verstärktem Rumpf und drei Erweiterungsräumen. Langsam und schwer zu verfehlen, aber zäh, mit großer Medbay und Platz für Module.",
        "hull": 36, "reactor": 8, "shield_recharge": 2.8,
        "systems": {"schilde": 2, "waffen": 3, "antrieb": 1, "sensoren": 1, "medbay": 2, "lebenserhaltung": 1, "cockpit": 1},
        "power": {"lebenserhaltung": 1, "schilde": 2, "antrieb": 1, "sensoren": 1},
        "weapons": ["bordkanone", "brandkanone"], "weapons_powered": 2, "weapon_slots": 3,
    },
}


def _mirror_rooms(sp):
    """Räume, Konsolen, Türen und Schleusen gespiegelt (Bug rechts)."""
    GW = sp["grid"][0]
    mx = lambda x: GW - 1 - x
    rooms = [(rid, label, system, GW - c - w, r, w, h, (mx(con[0]), con[1]) if con else None)
             for rid, label, system, c, r, w, h, con in sp["rooms"]]
    doors = [((mx(a[0]), a[1]), (mx(b[0]), b[1])) for a, b in sp["doors"]]
    locks = [((mx(t[0]), t[1]), (-d[0], d[1])) for t, d in sp["airlocks"]]
    return rooms, doors, locks


def build_svg(name):
    sp = SHIPS[name]
    W, H = sp["size"]
    X0, Y0 = sp["origin"]
    GW, GH = sp["grid"]
    X0m = W - (X0 + GW * T)  # Rasterursprung nach dem Spiegeln
    SE.SHIPS["_p"] = dict(sp, rooms=[])  # nur Rumpf, Räume zeichnen wir selbst (ungespiegelte Symbole)
    hull_svg = SE.build_svg("_p")
    del SE.SHIPS["_p"]
    defs = hull_svg[hull_svg.index("<defs>"):hull_svg.index("</defs>") + 7]
    body = hull_svg[hull_svg.index("</defs>") + 7:hull_svg.rindex("</svg>")]
    # Licht oben links trotz Spiegelung: Verlauf des Rumpfs umdrehen; Abgas und Düsen in Blau
    defs = defs.replace(f'x1="0" y1="0" x2="{W}" y2="{H}"', f'x1="{W}" y1="0" x2="0" y2="{H}"')
    for old, new in (("#D85A30", "#378ADD"), ("#FAC775", "#85B7EB"), ("#FDE6BF", "#D3E6F8")):
        body = body.replace(old, new)
    rooms, doors, _ = _mirror_rooms(sp)
    s = [f'<g transform="translate({W},0) scale(-1,1)">{body}</g>']
    for rid, label, system, c, r, w, h, _ in rooms:
        x, y = X0m + c * T, Y0 + r * T
        if rid.startswith("erweiterung"):
            s.append(f'<pattern id="hatch_{rid}" patternUnits="userSpaceOnUse" width="4" height="4">'
                     '<rect width="4" height="4" fill="#2A2F3A"/>'
                     '<path d="M0,4 L4,0 M-1,1 L1,-1 M3,5 L5,3" stroke="#424A56" stroke-width="1"/></pattern>')
            s.append(f'<rect x="{x}" y="{y}" width="{w * T}" height="{h * T}" fill="url(#hatch_{rid})"/>')
            cx, cy = x + w * T / 2, y + h * T / 2
            s.append(f'<rect x="{cx - 4}" y="{cy - 1}" width="8" height="2" fill="#C4CAD3"/>'
                     f'<rect x="{cx - 1}" y="{cy - 4}" width="2" height="8" fill="#C4CAD3"/>')
            continue
        for i in range(w):
            for j in range(h):
                f = "#2B3249" if (i + j) % 2 == 0 else "#20263A"
                s.append(f'<rect x="{x + i * T}" y="{y + j * T}" width="{T}" height="{T}" fill="{f}"/>')
        s.append(icon_svg(label, x + w * T / 2 - 6, y + h * T / 2 - 6))
    for rid, label, system, c, r, w, h, _ in rooms:
        x, y = X0m + c * T, Y0 + r * T
        s.append(f'<rect x="{x}" y="{y}" width="{w * T}" height="{h * T}" fill="none" stroke="#0A0B16" stroke-width="2"/>')
    for (a, b) in doors:
        if a[0] != b[0]:
            x, y = X0m + max(a[0], b[0]) * T, Y0 + a[1] * T + T / 2
            s.append(f'<rect x="{x - 1}" y="{y - 3}" width="2" height="6" fill="#A9B0BB"/>')
        else:
            x, y = X0m + a[0] * T + T / 2, Y0 + max(a[1], b[1]) * T
            s.append(f'<rect x="{x - 3}" y="{y - 1}" width="6" height="2" fill="#A9B0BB"/>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">'
            f'{defs}{"".join(s)}</svg>')


def ship_json(name):
    sp = SHIPS[name]
    W, H = sp["size"]
    X0, Y0 = sp["origin"]
    GW, GH = sp["grid"]
    SE.SHIPS["_p"] = sp
    m = SE.meta("_p")
    hull, *_ = SE._geometry(sp)
    del SE.SHIPS["_p"]
    x1, y1, x2, y2 = hull.bounds
    rooms, doors, locks = _mirror_rooms(sp)
    out = {"id": name}
    out.update({k: v for k, v in STATS[name].items() if k in ("name", "role", "description")})
    out["sprite"] = f"res://assets/ships/{name}.png"
    out["tile_size"] = T
    out["grid_origin"] = [W - (X0 + GW * T), Y0]
    out["grid_size"] = [GW, GH]
    for k, v in STATS[name].items():
        if k not in ("name", "role", "description"):
            out[k] = v
    out["weapon_mount"] = [W - m["weapon_mount"][0], m["weapon_mount"][1]]
    out["engines"] = [[W - e[0], e[1]] for e in m["engines"]]
    out["engine_dir"] = -1
    e = m["shield_ellipse"]
    out["shield_ellipse"] = [W - e[0], e[1], e[2], e[3]]
    out["hull_x"] = [int(W - x2), int(W - x1)]
    out["rooms"] = []
    for rid, label, system, c, r, w, h, con in rooms:
        room = {"id": rid, "name": label, "system": system, "pos": [c, r]}
        if (w, h) != (2, 2):
            room["size"] = [w, h]
        if con:
            room["console"] = list(con)
        out["rooms"].append(room)
    out["airlocks"] = [[list(t), list(d)] for t, d in locks]
    out["doors"] = [[list(a), list(b)] for a, b in doors]
    return out


def _dump(d):
    """JSON im Stil der übrigen Schiffsdateien: Räume und Türen je eine Zeile."""
    lines = ["{"]
    keys = list(d)
    for i, k in enumerate(keys):
        comma = "," if i < len(keys) - 1 else ""
        v = d[k]
        if k == "rooms":
            lines.append('  "rooms": [')
            lines += ["    " + json.dumps(r, ensure_ascii=False) + ("," if j < len(v) - 1 else "") for j, r in enumerate(v)]
            lines.append("  ]" + comma)
        elif k == "doors":
            lines.append('  "doors": [')
            lines.append("    " + ", ".join(json.dumps(p) for p in v))
            lines.append("  ]" + comma)
        else:
            lines.append(f"  {json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}{comma}")
    lines.append("}")
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    for name in SHIPS:
        sp = SHIPS[name]
        img = P.process(build_svg(name), sp["size"][0], sp["size"][1], 3)
        img.save(os.path.join(ROOT, "game", "assets", "ships", f"{name}.png"))
        with open(os.path.join(ROOT, "game", "data", "ships", f"{name}.json"), "w") as f:
            f.write(_dump(ship_json(name)))
        print(name)
