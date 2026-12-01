"""Bewegungsposen der kleinen Bord-Figur (16x16): Laufen, Reparieren, Kämpfen.

Jede Pose verschiebt Hände und Füße in der Materialkarte (Lage "Blick nach unten", vorne = +y),
bevor sie gedreht und schattiert wird. Hände liegen vorn (überdecken den Körper), Füße nur in
freie Felder (ein Fuß, der nach hinten geht, verschwindet unter dem Körper).

Sheet (build.py crew): Spalten = Richtungen (unten, oben, links, rechts), Zeilen = POSES.
Zeile 0 ist die bisherige Standfigur, alles andere kommt dazu (Godot: vframes = Höhe / 16).
"""

POSES = ["stand", "walk1", "walk2", "work1", "work2", "fight1", "fight2"]
# Rand um die Karte, damit verschobene Hände und Füße nicht abgeschnitten werden.
MARGIN = 3


def _side_cols(x, w):
    return x <= 1 or x >= w - 2


# Welche Felder der Karte Hände bzw. Füße sind: (zeichen, x, y, breite, höhe) -> bool
LIMBS = {
    "mensch": {"hands": lambda c, x, y, w, h: c == "S" and _side_cols(x, w), "feet": lambda c, x, y, w, h: c == "B"},
    "kithra": {"hands": lambda c, x, y, w, h: c == "L" and y >= 5, "feet": lambda c, x, y, w, h: c == "L" and y <= 3},
    "androide": {"hands": lambda c, x, y, w, h: c == "J", "feet": lambda c, x, y, w, h: c == "B"},
    "veyari": {"hands": lambda c, x, y, w, h: c == "A", "feet": lambda c, x, y, w, h: c == "R" and y == h - 1},
    "ormok": {"hands": lambda c, x, y, w, h: c == "P", "feet": lambda c, x, y, w, h: False},
    "petrani": {"hands": lambda c, x, y, w, h: c == "S" and y >= 7 and _side_cols(x, w), "feet": lambda c, x, y, w, h: c == "B"},
}

# Verschiebung je Pose: (linke Hand, rechte Hand, linker Fuß, rechter Fuß) als (dx, dy).
# dx > 0 heißt für die linke Hand "zur Mitte", für die rechte wird dx gespiegelt.
SHIFTS = {
    "stand": ((0, 0), (0, 0), (0, 0), (0, 0)),
    # Gehen: Arme schwingen gegengleich zu den Füßen
    "walk1": ((0, 1), (0, -1), (0, -1), (0, 1)),
    "walk2": ((0, -1), (0, 1), (0, 1), (0, -1)),
    # Reparieren: beide Hände vorn am Gerät, auf und ab
    "work1": ((1, 1), (1, 1), (0, 0), (0, 0)),
    "work2": ((1, 2), (1, 2), (0, 0), (0, 0)),
    # Kämpfen: abwechselnd ein Schlag nach vorn, die andere Hand als Deckung
    "fight1": ((2, 3), (1, 0), (0, 1), (0, 0)),
    "fight2": ((1, 0), (2, 3), (0, 0), (0, 1)),
}


def pose_rows(rows, species, pose):
    """Materialkarte mit Rand MARGIN, Hände und Füße für die Pose verschoben."""
    h, w = len(rows), len(rows[0])
    m = MARGIN
    grid = [["."] * (w + 2 * m) for _ in range(h + 2 * m)]
    limbs = LIMBS[species]
    hands, feet = [], []
    for y in range(h):
        for x in range(w):
            c = rows[y][x]
            if c == ".":
                continue
            if limbs["hands"](c, x, y, w, h):
                hands.append((x, y, c))
            elif limbs["feet"](c, x, y, w, h):
                feet.append((x, y, c))
            else:
                grid[y + m][x + m] = c
    lh, rh, lf, rf = SHIFTS[pose]
    mid = (w - 1) / 2.0

    def offset(x, left, right):
        dx, dy = left if x < mid else right
        return (dx if x < mid else -dx), dy

    for x, y, c in feet:
        dx, dy = offset(x, lf, rf)
        if grid[y + m + dy][x + m + dx] == ".":
            grid[y + m + dy][x + m + dx] = c
    for x, y, c in hands:
        dx, dy = offset(x, lh, rh)
        grid[y + m + dy][x + m + dx] = c
    return ["".join(r) for r in grid]
