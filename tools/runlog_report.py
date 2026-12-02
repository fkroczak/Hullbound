#!/usr/bin/env python3
"""Wertet die Run-Protokolle von Hullbound aus (Balancing).

Das Spiel schreibt je Run `user://runlogs/run-<Zeit>.json` (siehe game/scripts/core/run_log.gd).
Dieses Skript liest solche Dateien und gibt einen deutschen Textbericht aus: Siege und Niederlagen
je Modus und Schwierigkeit, Ursachen, erreichte Sektoren, Spielzeit, Verlauf von Hülle, Treibstoff
und Rohstoffen je Sektor, teuerste Gegner und Ereignisse, Crew-Verluste und Treibstoff-Engpässe.

Nur Python-Standardbibliothek.

  python3 tools/runlog_report.py                       # Standardordner von Godot
  python3 tools/runlog_report.py pfad/zu/runlogs datei.json
  python3 tools/runlog_report.py handy.json   # Bündel aus „ALLE PROTOKOLLE KOPIEREN“ (vom Handy eingefügt)
  python3 tools/runlog_report.py antworten.csv  # geteilte Protokolle: Google Tabelle als CSV heruntergeladen
  python3 tools/runlog_report.py --modus jagd --schwierigkeit schwer
  python3 tools/runlog_report.py --csv stationen.csv   # zusätzlich je Station eine Zeile
  python3 tools/runlog_report.py --json                # Auswertung als JSON statt Text
  python3 tools/runlog_report.py --selftest            # prüft das Skript mit tools/runlog_fixtures
"""

from __future__ import annotations

import argparse
import base64
import csv
import gzip
import json
import os
import re
import statistics
import sys
from collections import Counter, defaultdict
from datetime import datetime
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
FIXTURES = Path(__file__).resolve().parent / "runlog_fixtures"

# Ausgänge eines Kampfs (RunState.finish_battle)
OUTCOMES = ["sieg", "gekapert", "entkommen", "gegner_entkommen", "niederlage"]
OUTCOME_NAMES = {"sieg": "Sieg", "gekapert": "gekapert", "entkommen": "Flucht",
                 "gegner_entkommen": "Gegner entkommen", "niederlage": "Niederlage"}
KIND_NAMES = {"jaeger": "Jäger", "boss": "Boss", "ereignis": "Ereignis", "kampf": "Kampf"}
RESULT_NAMES = {"geschafft": "geschafft", "verloren": "verloren", "": "offen"}
MODE_NAMES = {"jagd": "Jagd", "endlos": "Endlos"}
DEFAULT_DIFFICULTY = "normal"  # Loadout.DEFAULT_DIFFICULTY


# --- Einlesen ---------------------------------------------------------------


def project_name() -> str:
    """Projektname aus game/project.godot (config/name), sonst "Hullbound"."""
    try:
        text = (REPO / "game" / "project.godot").read_text(encoding="utf-8")
    except OSError:
        return "Hullbound"
    m = re.search(r'^config/name\s*=\s*"([^"]*)"', text, re.M)
    return m.group(1) if m else "Hullbound"


def default_dirs() -> list[Path]:
    """Übliche Orte von user://runlogs je Betriebssystem."""
    name = project_name()
    home = Path.home()
    dirs = []
    xdg = os.environ.get("XDG_DATA_HOME")
    base = Path(xdg) if xdg else home / ".local" / "share"
    dirs.append(base / "godot" / "app_userdata" / name / "runlogs")
    dirs.append(base / name / "runlogs")  # bei use_custom_user_dir
    if os.environ.get("APPDATA"):
        dirs.append(Path(os.environ["APPDATA"]) / "Godot" / "app_userdata" / name / "runlogs")
    dirs.append(home / "Library" / "Application Support" / "Godot" / "app_userdata" / name / "runlogs")
    return dirs


def find_files(paths: list[str]) -> list[Path]:
    files: list[Path] = []
    for p in paths:
        path = Path(p).expanduser()
        if path.is_dir():
            found = sorted(path.glob("run-*.json")) or sorted(path.glob("*.json"))
            files.extend(found)
        elif path.is_file():
            files.append(path)
        else:
            print(f"Warnung: {path} nicht gefunden", file=sys.stderr)
    return files


def _int(v, default=0) -> int:
    try:
        return int(v)
    except (TypeError, ValueError):
        return default


def _float(v, default=0.0) -> float:
    try:
        return float(v)
    except (TypeError, ValueError):
        return default


def _list(v) -> list:
    return v if isinstance(v, list) else []


def _time(v):
    try:
        return datetime.fromisoformat(str(v))
    except ValueError:
        return None


# Todesursachen der Crew (Feld crew_causes, siehe ShipState.death_causes)
CAUSES = {"entern": "Enterer", "treffer": "Treffer", "feuer": "Feuer", "sauerstoff": "Sauerstoff",
          "drueben": "auf dem Gegnerschiff", "aussenteam": "Außeneinsatz", "ereignis": "Ereignis"}


def parse_run(data, source: str) -> dict | None:
    """Bringt ein Protokoll (dict aus der Datei) in eine feste Form. None, wenn es keins ist.
    Nimmt auch einen Spielstand (savegame.json, Feld run.log)."""
    if not isinstance(data, dict):
        return None
    if "entries" not in data:
        run = data.get("run") if isinstance(data.get("run"), dict) else {}
        inner = data.get("log") or run.get("log")
        if not isinstance(inner, dict):
            return None
        data = inner
    loadout = data.get("loadout") if isinstance(data.get("loadout"), dict) else {}
    entries = []
    for i, e in enumerate(_list(data.get("entries"))):
        if not isinstance(e, dict):
            continue
        entries.append({
            "step": _int(e.get("step"), i),
            "kind": str(e.get("kind", "")),
            "sector": max(_int(e.get("sector"), 1), 1),
            "jump": _int(e.get("jump")),
            "node": _int(e.get("node"), -1),
            "type": str(e.get("type", "")),
            "events": [str(x) for x in _list(e.get("events"))],
            "battles": [b for b in _list(e.get("battles")) if isinstance(b, dict)],
            # fehlt die Änderung (offene letzte Station), zählt sie als 0
            "closed": "hull" in e,
            "hull": _int(e.get("hull")),
            "fuel": _int(e.get("fuel")),
            "scrap": _int(e.get("scrap")),
            "crew_lost": [str(x) for x in _list(e.get("crew_lost"))],
            "crew_causes": {str(k): str(v) for k, v in (e.get("crew_causes") or {}).items()}
            if isinstance(e.get("crew_causes"), dict) else {},
            "crew_gained": [str(x) for x in _list(e.get("crew_gained"))],
            "distress": bool(e.get("distress", False)),
            "quest": str(e.get("quest", "")),
            "landed": bool(e.get("landed", False)),
            "away": e.get("away") if isinstance(e.get("away"), dict) else None,
        })
    start = data.get("start") if isinstance(data.get("start"), dict) else {}
    run = {
        "file": source,
        "started": str(data.get("started", "")),
        "ended": str(data.get("ended", "")),
        "mode": str(data.get("mode", "")) or "?",
        "difficulty": str(loadout.get("difficulty", "")) or (DEFAULT_DIFFICULTY if loadout else "?"),
        "ship": str(loadout.get("ship", "")) or "?",
        "seed": data.get("seed"),
        "play_time": _float(data.get("play_time")),
        "result": str(data.get("result", "")),
        "cause": str(data.get("cause", "")),
        "partial": bool(data.get("partial", False)),
        "entries": entries,
    }
    _reconstruct(run, start)
    run["sector_reached"] = max((e["sector"] for e in entries), default=0)
    return run


def _reconstruct(run: dict, start: dict) -> None:
    """Absolute Werte je Station. Das Protokoll speichert nur Änderungen und den Stand zu Beginn
    der letzten Station (`start`); von dort wird rückwärts gerechnet. Ohne `start` bleibt None."""
    entries = run["entries"]
    for e in entries:
        for k in ("hull", "fuel", "scrap"):
            e[k + "_before"] = None
            e[k + "_after"] = None
    for k in ("hull", "fuel", "scrap"):
        if k not in start or not entries:
            continue
        # Ende einer Station = Beginn der nächsten; Beginn = Ende minus eigene Änderung
        value = _int(start.get(k))  # Beginn der letzten Station
        for e in reversed(entries):
            e[k + "_after"] = value + e[k] if e is entries[-1] else value
            e[k + "_before"] = e[k + "_after"] - e[k]
            value = e[k + "_before"]


GZ_PREFIX = "gz1:"  # lange Protokolle aus dem Spiel: gzip + Base64 (game/scripts/core/run_share.gd)


def decode_shared(value: str) -> str:
    value = value.strip()
    if value.startswith(GZ_PREFIX):
        return gzip.decompress(base64.b64decode(value[len(GZ_PREFIX):])).decode("utf-8")
    return value


def load_csv(f: Path) -> tuple[list[dict], list[str]]:
    """Geteilte Protokolle: Antworten-Tabelle des Google Formulars als CSV (Datei → Herunterladen →
    CSV). Spalte „log“ (sonst die letzte), je Zeile ein Protokoll, gzip-Einträge werden entpackt."""
    runs, problems = [], []
    csv.field_size_limit(10_000_000)
    try:
        rows = list(csv.DictReader(f.open(encoding="utf-8-sig", newline="")))
    except (OSError, csv.Error) as err:
        return [], [f"{f.name}: nicht lesbar ({err.__class__.__name__})"]
    for i, row in enumerate(rows, start=2):  # Zeile 1 = Kopf
        value = row.get("log")
        if value is None and row:
            value = list(row.values())[-1]
        try:
            data = json.loads(decode_shared(value or ""))
        except (ValueError, OSError, EOFError) as err:
            problems.append(f"{f.name} Zeile {i}: nicht lesbar ({err.__class__.__name__})")
            continue
        run = parse_run(data, f"{f.name}#Zeile{i}") if isinstance(data, dict) else None
        if run is None:
            problems.append(f"{f.name} Zeile {i}: kein Run-Protokoll")
        else:
            runs.append(run)
    return runs, problems


def load_runs(files: list[Path]) -> tuple[list[dict], list[str]]:
    runs, problems = [], []
    for f in files:
        if f.suffix.lower() == ".csv":
            r, p = load_csv(f)
            runs.extend(r)
            problems.extend(p)
            continue
        try:
            data = json.loads(f.read_text(encoding="utf-8"))
        except (OSError, ValueError) as err:
            problems.append(f"{f.name}: nicht lesbar ({err.__class__.__name__})")
            continue
        # Bündel aus dem Spiel („ALLE PROTOKOLLE KOPIEREN“): {"runlogs": [...]}, auch als blanke Liste
        bundle = data.get("runlogs") if isinstance(data, dict) else data
        if isinstance(bundle, list):
            for i, item in enumerate(bundle):
                name = item.get("file") if isinstance(item, dict) and item.get("file") else f"#{i + 1}"
                run = parse_run(item, str(f.with_name(name)))
                if run is None:
                    problems.append(f"{f.name}#{name}: kein Run-Protokoll")
                else:
                    runs.append(run)
            continue
        run = parse_run(data, str(f))
        if run is None:
            problems.append(f"{f.name}: kein Run-Protokoll")
        else:
            runs.append(run)
    return runs, problems


def event_titles() -> dict[str, str]:
    """Titel der Ereignisse aus game/data (falls vorhanden), für lesbarere Namen."""
    titles = {}
    for name in ("events.json", "planet_events.json"):
        try:
            data = json.loads((REPO / "game" / "data" / name).read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for e in _list(data.get("events") if isinstance(data, dict) else data):
            if isinstance(e, dict) and e.get("id"):
                titles[str(e["id"])] = str(e.get("title", ""))
    return titles


# --- Auswertung -------------------------------------------------------------


def label(e: dict) -> str:
    """Wie RunLog.label: woran eine Station hängt."""
    if e["battles"]:
        b = e["battles"][-1]
        return f"Kampf: {b.get('enemy', '?') or '?'}"
    if e["events"]:
        return f"Ereignis: {e['events'][0]}"
    return {"haendler": "Händler", "reparatur": "Reparaturstation"}.get(e["type"]) or (
        "Start" if e["kind"] == "start" else ("Sektorsprung" if e["kind"] == "sektor" else f"Sprung ({e['type'] or '?'})"))


def distress_count(e: dict) -> int:
    """Notsignale an einer Station: `distress` ist nur ein Merker, jede Antwort ist ein notsignal_*-Ereignis."""
    return max(int(e["distress"]), sum(ev.startswith("notsignal") for ev in e["events"]))


def _avg(values):
    values = [v for v in values if v is not None]
    return sum(values) / len(values) if values else None


def analyze(runs: list[dict]) -> dict:
    s: dict = {"runs": len(runs), "partial": sum(r["partial"] for r in runs)}

    # Ergebnisse je Modus und Schwierigkeit
    groups: dict = defaultdict(Counter)
    for r in runs:
        groups[(r["mode"], r["difficulty"])][r["result"]] += 1
    s["results"] = []
    for (mode, diff), c in sorted(groups.items()):
        done = c["geschafft"] + c["verloren"]
        s["results"].append({"mode": mode, "difficulty": diff, "runs": sum(c.values()),
                             "won": c["geschafft"], "lost": c["verloren"], "open": c[""],
                             "win_rate": c["geschafft"] / done if done and mode != "endlos" else None})
    s["causes"] = Counter(r["cause"] or "?" for r in runs if r["result"] == "verloren").most_common()
    s["sectors_reached"] = sorted(Counter(r["sector_reached"] for r in runs).items())
    s["ships"] = Counter(r["ship"] for r in runs).most_common()

    # Dauer
    times = [r["play_time"] for r in runs if r["play_time"] > 0]
    jumps = [sum(e["kind"] in ("sprung", "sektor") for e in r["entries"]) for r in runs]
    s["duration"] = {
        "play_avg": _avg(times), "play_median": statistics.median(times) if times else None,
        "play_min": min(times, default=None), "play_max": max(times, default=None),
        "jumps_avg": _avg(jumps),
        "by_result": {RESULT_NAMES.get(k, k): _avg([r["play_time"] for r in runs if r["result"] == k and r["play_time"] > 0])
                      for k in sorted({r["result"] for r in runs})},
    }

    # Verlauf je Sektor (Durchschnitt über die Runs, die den Sektor erreicht haben)
    per_sector: dict = defaultdict(lambda: defaultdict(list))
    for r in runs:
        by_sec: dict = defaultdict(list)
        for e in r["entries"]:
            by_sec[e["sector"]].append(e)
        for sec, es in by_sec.items():
            d = per_sector[sec]
            d["runs"].append(1)
            d["stations"].append(len(es))
            for k in ("hull", "fuel", "scrap"):
                d[k + "_start"].append(es[0][k + "_before"])
                d[k + "_end"].append(es[-1][k + "_after"])
                d[k + "_delta"].append(sum(e[k] for e in es))
            d["battles"].append(sum(len(e["battles"]) for e in es))
            d["crew_lost"].append(sum(len(e["crew_lost"]) for e in es))
    s["sectors"] = []
    for sec in sorted(per_sector):
        d = per_sector[sec]
        row = {"sector": sec, "runs": len(d["runs"]), "stations": _avg(d["stations"]),
               "battles": _avg(d["battles"]), "crew_lost": _avg(d["crew_lost"])}
        for k in ("hull", "fuel", "scrap"):
            for part in ("start", "end", "delta"):
                row[f"{k}_{part}"] = _avg(d[f"{k}_{part}"])
        s["sectors"].append(row)

    # Gegner: Hüllenänderung der Kampfstation, bei mehreren Kämpfen an einer Station geteilt
    enemies: dict = {}
    for r in runs:
        for e in r["entries"]:
            n = len(e["battles"])
            for b in e["battles"]:
                key = (str(b.get("enemy", "")) or "?", str(b.get("kind", "")) or "?")
                g = enemies.setdefault(key, {"enemy": key[0], "kind": key[1], "count": 0, "hull": [],
                                             "outcomes": Counter(), "crew_lost": 0, "sectors": Counter()})
                g["count"] += 1
                g["hull"].append(e["hull"] / n)
                g["outcomes"][str(b.get("outcome", "?"))] += 1
                g["crew_lost"] += len(e["crew_lost"]) / n
                g["sectors"][e["sector"]] += 1
    s["enemies"] = sorted(({**g, "hull_avg": _avg(g["hull"]), "hull_sum": sum(g["hull"]),
                            "outcomes": dict(g["outcomes"]), "sectors": dict(sorted(g["sectors"].items())),
                            "hull": None} for g in enemies.values()),
                          key=lambda g: (g["hull_avg"], -g["count"]))
    for g in s["enemies"]:
        del g["hull"]

    # Ereignisse: Häufigkeit über alle Nennungen; Änderungen aus Stationen, an denen es das erste war
    titles = event_titles()
    events: dict = {}
    for r in runs:
        for e in r["entries"]:
            for i, ev in enumerate(e["events"]):
                g = events.setdefault(ev, {"id": ev, "title": titles.get(ev, ""), "count": 0, "first": 0,
                                           "hull": [], "fuel": [], "scrap": [], "crew_lost": 0,
                                           "crew_gained": 0, "with_battle": 0})
                g["count"] += 1
                if i == 0:
                    g["first"] += 1
                    for k in ("hull", "fuel", "scrap"):
                        g[k].append(e[k])
                    g["crew_lost"] += len(e["crew_lost"])
                    g["crew_gained"] += len(e["crew_gained"])
                    g["with_battle"] += bool(e["battles"])
    rows = []
    for g in events.values():
        row = {k: v for k, v in g.items() if k not in ("hull", "fuel", "scrap")}
        for k in ("hull", "fuel", "scrap"):
            row[k + "_avg"] = _avg(g[k])
        rows.append(row)
    # teuer = viel Hülle verloren, dann wenig Rohstoffe gewonnen
    s["events"] = sorted(rows, key=lambda g: (g["hull_avg"] if g["hull_avg"] is not None else 0,
                                              g["scrap_avg"] if g["scrap_avg"] is not None else 0, -g["count"]))

    # Crew-Verluste
    where = Counter()
    by_sector = Counter()
    causes = Counter()
    names = []
    for r in runs:
        for e in r["entries"]:
            for name in e["crew_lost"]:
                where[label(e)] += 1
                by_sector[e["sector"]] += 1
                cause = CAUSES.get(e["crew_causes"].get(name, ""), "unbekannt")
                causes[cause] += 1
                names.append({"run": Path(r["file"]).name, "name": name, "sector": e["sector"],
                              "jump": e["jump"], "where": label(e), "cause": cause})
    away = [e["away"] for r in runs for e in r["entries"] if e["away"]]
    s["crew"] = {"lost": sum(where.values()), "where": where.most_common(), "causes": causes.most_common(), "by_sector": sorted(by_sector.items()),
                 "gained": sum(len(e["crew_gained"]) for r in runs for e in r["entries"]),
                 "away_missions": len(away), "away_dead": sum(_int(a.get("dead")) for a in away),
                 "away_failed": sum(1 for a in away if not a.get("success", True)), "list": names}

    # Treibstoff-Engpässe
    distress = [sum(distress_count(e) for e in r["entries"]) for r in runs]
    zero = []
    for r in runs:
        for e in r["entries"]:
            if e["fuel_after"] is not None and e["fuel_after"] <= 0:
                zero.append({"run": Path(r["file"]).name, "sector": e["sector"], "jump": e["jump"], "where": label(e)})
    distress_events = Counter(ev for r in runs for e in r["entries"] if e["distress"]
                              for ev in e["events"] if ev.startswith("notsignal"))
    s["fuel"] = {"distress_total": sum(distress), "runs_with_distress": sum(1 for d in distress if d),
                 "distress_max": max(distress, default=0),
                 "distress_by_sector": sorted(sum((Counter({e["sector"]: distress_count(e)}) for r in runs
                                                  for e in r["entries"] if distress_count(e)), Counter()).items()),
                 "distress_events": distress_events.most_common(),
                 "zero_stations": len(zero), "runs_with_zero": len({z["run"] for z in zero}),
                 "zero_by_sector": sorted(Counter(z["sector"] for z in zero).items()),
                 "zero_where": Counter(z["where"] for z in zero).most_common(),
                 "lost_at_zero": sum(1 for r in runs if r["result"] == "verloren" and r["entries"]
                                     and r["entries"][-1]["fuel_after"] is not None
                                     and r["entries"][-1]["fuel_after"] <= 0)}
    return s


# --- Ausgabe ----------------------------------------------------------------


def num(v, digits=1, sign=False) -> str:
    if v is None:
        return "–"
    text = f"{v:+.{digits}f}" if sign else f"{v:.{digits}f}"
    return text.replace(".", ",")


def pct(v) -> str:
    return "–" if v is None else f"{round(v * 100)} %"


def dur(sec) -> str:
    if sec is None:
        return "–"
    sec = int(sec)
    return f"{sec // 3600} h {sec % 3600 // 60:02d} min" if sec >= 3600 else f"{sec // 60} min {sec % 60:02d} s"


def table(header: list[str], rows: list[list], right: set[int] | None = None) -> list[str]:
    right = right if right is not None else set(range(1, len(header)))
    cells = [[str(c) for c in row] for row in [header] + rows]
    width = [max(len(r[i]) for r in cells) for i in range(len(header))]
    out = []
    for n, row in enumerate(cells):
        out.append("  " + "  ".join(c.rjust(width[i]) if i in right else c.ljust(width[i]) for i, c in enumerate(row)).rstrip())
        if n == 0:
            out.append("  " + "  ".join("-" * w for w in width))
    return out


def report(s: dict, top: int = 10, filters: str = "") -> str:
    L: list[str] = []
    add = L.append
    add("HULLBOUND · AUSWERTUNG DER RUN-PROTOKOLLE")
    add("=" * 41)
    add(f"Runs: {s['runs']}" + (f" (davon {s['partial']} nur teilweise protokolliert)" if s["partial"] else "")
        + (f" · Filter: {filters}" if filters else ""))
    if not s["runs"]:
        return "\n".join(L + ["Keine Runs gefunden."]) + "\n"

    add("\nERGEBNISSE")
    L.extend(table(["Modus", "Schwierigkeit", "Runs", "geschafft", "verloren", "offen", "Siegquote"],
                   [[MODE_NAMES.get(r["mode"], r["mode"]), r["difficulty"], r["runs"], r["won"], r["lost"], r["open"],
                     pct(r["win_rate"])] for r in s["results"]],
                   right={2, 3, 4, 5, 6}))
    add("  (Endlos hat kein Ende: dort zählt der erreichte Sektor.)")
    if s["ships"]:
        add("  Schiffe: " + ", ".join(f"{k} {v}×" for k, v in s["ships"]))

    add("\nURSACHEN DER NIEDERLAGEN")
    L.extend([f"  {v:3d} × {k}" for k, v in s["causes"]] or ["  keine"])

    add("\nERREICHTER SEKTOR")
    most = max((v for _, v in s["sectors_reached"]), default=1)
    for sec, v in s["sectors_reached"]:
        add(f"  Sektor {sec:2d}: {v:3d}  " + "#" * max(1, round(20 * v / most)))

    d = s["duration"]
    add("\nSPIELDAUER (ohne Pausen und Dialoge)")
    add(f"  Ø {dur(d['play_avg'])} · Median {dur(d['play_median'])} · kürzester {dur(d['play_min'])} · längster {dur(d['play_max'])}")
    add(f"  Ø protokollierte Sprünge je Run: {num(d['jumps_avg'])}")
    add("  Ø nach Ergebnis: " + ", ".join(f"{k} {dur(v)}" for k, v in d["by_result"].items()))

    add("\nVERLAUF JE SEKTOR (Ø je Run, Anfang → Ende und Summe der Änderungen)")
    L.extend(table(["Sektor", "Runs", "Stationen", "Kämpfe", "Hülle", "ΔHülle", "Treibstoff", "ΔTreibst.",
                    "Rohstoffe", "ΔRohst.", "Crew †"],
                   [[r["sector"], r["runs"], num(r["stations"]), num(r["battles"]),
                     f"{num(r['hull_start'])} → {num(r['hull_end'])}", num(r["hull_delta"], sign=True),
                     f"{num(r['fuel_start'])} → {num(r['fuel_end'])}", num(r["fuel_delta"], sign=True),
                     f"{num(r['scrap_start'])} → {num(r['scrap_end'])}", num(r["scrap_delta"], sign=True),
                     num(r["crew_lost"])] for r in s["sectors"]]))

    add(f"\nTEUERSTE GEGNER (Hülle je Kampf; Top {top})")
    L.extend(table(["Gegner", "Art", "Kämpfe", "Ø Hülle", "Σ Hülle", "Sieg", "gekap.", "Flucht", "Gegner weg",
                    "Niederl.", "Crew †", "Sektoren"],
                   [[g["enemy"], KIND_NAMES.get(g["kind"], g["kind"]), g["count"], num(g["hull_avg"], sign=True),
                     num(g["hull_sum"], 0, sign=True), g["outcomes"].get("sieg", 0), g["outcomes"].get("gekapert", 0),
                     g["outcomes"].get("entkommen", 0), g["outcomes"].get("gegner_entkommen", 0),
                     g["outcomes"].get("niederlage", 0), num(g["crew_lost"], 0),
                     ",".join(str(k) for k in g["sectors"])] for g in s["enemies"][:top]], right={2, 3, 4, 5, 6, 7, 8, 9, 10}))
    add("  (Hülle = Änderung an der Kampfstation; mehrere Kämpfe an einer Station teilen sie.)")

    add(f"\nTEUERSTE EREIGNISSE (Ø Änderung der Station; Top {top})")
    L.extend(table(["Ereignis", "Titel", "Anzahl", "Ø Hülle", "Ø Treibst.", "Ø Rohst.", "Crew †", "Crew +", "mit Kampf"],
                   [[g["id"], g["title"][:28], g["count"], num(g["hull_avg"], sign=True), num(g["fuel_avg"], sign=True),
                     num(g["scrap_avg"], sign=True), g["crew_lost"], g["crew_gained"], g["with_battle"]]
                    for g in s["events"][:top]], right={2, 3, 4, 5, 6, 7, 8}))
    add("  (Treibstoff inkl. Sprungkosten, meist −1. Änderungen nur aus Stationen, an denen das Ereignis das erste war.)")

    c = s["crew"]
    add("\nCREW-VERLUSTE")
    add(f"  verloren: {c['lost']} · neu an Bord: {c['gained']} · Außeneinsätze: {c['away_missions']}"
        f" (gescheitert {c['away_failed']}, Tote {c['away_dead']})")
    if c["by_sector"]:
        add("  je Sektor: " + ", ".join(f"S{k}: {v}" for k, v in c["by_sector"]))
    if c["causes"]:
        add("  Ursachen: " + ", ".join(f"{k} {v}×" for k, v in c["causes"]) + "  (unbekannt = ältere Protokolle ohne Ursache)")
    L.extend([f"  {v:3d} × {k}" for k, v in c["where"][:top]])

    f = s["fuel"]
    add("\nTREIBSTOFF-ENGPÄSSE")
    add(f"  Notsignale: {f['distress_total']} in {f['runs_with_distress']} Runs (höchstens {f['distress_max']} in einem Run)")
    if f["distress_by_sector"]:
        add("  Notsignale je Sektor: " + ", ".join(f"S{k}: {v}" for k, v in f["distress_by_sector"]))
    if f["distress_events"]:
        add("  Antworten: " + ", ".join(f"{k} {v}×" for k, v in f["distress_events"]))
    add(f"  Stationen mit Treibstoff 0 am Ende: {f['zero_stations']} in {f['runs_with_zero']} Runs;"
        f" verloren mit leerem Tank: {f['lost_at_zero']}")
    if f["zero_by_sector"]:
        add("  Treibstoff 0 je Sektor: " + ", ".join(f"S{k}: {v}" for k, v in f["zero_by_sector"]))
    L.extend([f"  {v:3d} × {k}" for k, v in f["zero_where"][:5]])
    return "\n".join(L) + "\n"


CSV_FIELDS = ["datei", "start", "modus", "schwierigkeit", "schiff", "ergebnis", "ursache", "teilweise",
              "schritt", "art", "sektor", "sprung", "knoten", "typ", "station", "ereignisse", "kaempfe",
              "huelle", "treibstoff", "rohstoffe", "huelle_danach", "treibstoff_danach", "rohstoffe_danach",
              "crew_verloren", "crew_neu", "notsignal", "auftrag", "gelandet", "ausseneinsatz"]


def write_csv(runs: list[dict], path: str) -> None:
    with open(path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh, delimiter=";")
        w.writerow(CSV_FIELDS)
        for r in runs:
            for e in r["entries"]:
                w.writerow([Path(r["file"]).name, r["started"], r["mode"], r["difficulty"], r["ship"], r["result"],
                            r["cause"], int(r["partial"]), e["step"], e["kind"], e["sector"], e["jump"], e["node"],
                            e["type"], label(e), "|".join(e["events"]),
                            "|".join(f"{b.get('enemy', '?')}/{b.get('kind', '?')}/{b.get('outcome', '?')}" for b in e["battles"]),
                            e["hull"], e["fuel"], e["scrap"], e["hull_after"], e["fuel_after"], e["scrap_after"],
                            "|".join(e["crew_lost"]), "|".join(e["crew_gained"]), int(e["distress"]), e["quest"],
                            int(e["landed"]), json.dumps(e["away"], ensure_ascii=False) if e["away"] else ""])


def select(runs: list[dict], modus: str | None, schwierigkeit: str | None, schiff: str | None) -> list[dict]:
    return [r for r in runs
            if (not modus or r["mode"] == modus.lower())
            and (not schwierigkeit or r["difficulty"] == schwierigkeit.lower())
            and (not schiff or r["ship"] == schiff.lower())]


# --- Selbsttest -------------------------------------------------------------


def selftest() -> int:
    errors = []

    def check(cond, msg):
        if not cond:
            errors.append(msg)

    runs, problems = load_runs(find_files([str(FIXTURES)]))
    check(any("run-kaputt" in p for p in problems), f"kaputte Datei nicht gemeldet: {problems}")
    check(len(runs) == 5, f"5 Protokolle erwartet, {len(runs)} gelesen")
    by_name = {Path(r["file"]).name: r for r in runs}

    # Bündel aus dem Spiel (alle Protokolle aus der Zwischenablage in einer Datei)
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        bundle = Path(tmp) / "handy.json"
        items = []
        for name in ("run-echt-jagd-schwer.json", "run-synth-endlos-crew.json"):
            item = json.loads((FIXTURES / name).read_text(encoding="utf-8"))
            item["file"] = name
            items.append(item)
        bundle.write_text(json.dumps({"runlogs": items + [{"kaputt": 1}]}), encoding="utf-8")
        b_runs, b_problems = load_runs(find_files([str(bundle)]))
        check([Path(r["file"]).name for r in b_runs] == ["run-echt-jagd-schwer.json", "run-synth-endlos-crew.json"],
              f"Bündel falsch gelesen: {[r['file'] for r in b_runs]}")
        check(len(b_problems) == 1, f"kaputter Eintrag im Bündel nicht gemeldet: {b_problems}")

        # Geteilte Protokolle: CSV aus der Google Tabelle (ein Eintrag lesbar, einer gzip, einer kaputt)
        table = Path(tmp) / "antworten.csv"
        plain = json.dumps(items[0])
        packed = GZ_PREFIX + base64.b64encode(gzip.compress(json.dumps(items[1]).encode("utf-8"))).decode("ascii")
        with table.open("w", encoding="utf-8", newline="") as out:
            w = csv.writer(out)
            w.writerow(["Zeitstempel", "log"])
            w.writerows([["1.12.2026 10:00:00", plain], ["1.12.2026 10:05:00", packed], ["1.12.2026 10:06:00", "probe"]])
        c_runs, c_problems = load_runs(find_files([str(table)]))
        check(len(c_runs) == 2 and c_runs[1].get("mode") == "endlos", f"CSV falsch gelesen: {[r['file'] for r in c_runs]}")
        check(len(c_problems) == 1, f"kaputte CSV-Zeile nicht gemeldet: {c_problems}")

    # echtes Protokoll aus dem Spiel: Rückrechnung muss beim Startschiff (30 Hülle) beginnen und bei 0 enden
    real = by_name.get("run-echt-jagd-schwer.json")
    check(real is not None and real["entries"][0]["hull_before"] == 30 and real["entries"][-1]["hull_after"] == 0,
          "echtes Protokoll falsch zurückgerechnet")

    won = by_name.get("run-synth-jagd-geschafft.json")
    check(won is not None and won["result"] == "geschafft" and won["sector_reached"] == 4, "geschaffter Run falsch gelesen")
    if won:
        first, last = won["entries"][0], won["entries"][-1]
        check(first["hull_before"] == 30 and first["fuel_before"] == 7 and first["scrap_before"] == 30,
              f"Rückrechnung Start falsch: {first['hull_before']}/{first['fuel_before']}")
        check(last["hull_after"] == 10 and last["fuel_after"] == 4, f"Rückrechnung Ende falsch: {last['hull_after']}")
        for a, b in zip(won["entries"], won["entries"][1:]):
            check(a["fuel_after"] == b["fuel_before"], "Stationen hängen nicht aneinander")

    old = by_name.get("run-synth-alt-partial.json")
    check(old is not None and old["partial"] and old["difficulty"] == "?" and old["entries"][-1]["hull_after"] is None,
          "altes Protokoll ohne Felder falsch")
    check(by_name.get("run-synth-endlos-crew.json", {}).get("mode") == "endlos", "Endlos-Run fehlt")
    check(len(select(runs, "jagd", "schwer", None)) == 2 and len(select(runs, "endlos", None, None)) == 1, "Filter falsch")

    s = analyze([r for r in runs if "synth" in r["file"]])
    res = {(r["mode"], r["difficulty"]): r for r in s["results"]}
    check(res.get(("jagd", "normal"), {}).get("won") == 1 and res[("jagd", "normal")]["win_rate"] == 1.0,
          "Sieg Jagd/normal fehlt")
    check(res.get(("jagd", "schwer"), {}).get("win_rate") == 0.0, "Siegquote Jagd/schwer falsch")
    check(("Hülle zerstört (Hornisse)", 1) in s["causes"] and ("Crew tot", 2) in s["causes"], f"Ursachen: {s['causes']}")
    check(s["sectors_reached"] == [(2, 2), (3, 1), (4, 1)], f"Sektoren: {s['sectors_reached']}")
    boss = [g for g in s["enemies"] if g["enemy"] == "Hornisse"]
    check(len(boss) == 1 and boss[0]["count"] == 2 and boss[0]["outcomes"] == {"gekapert": 1, "niederlage": 1}
          and boss[0]["hull_avg"] == -8.5, f"Boss Hornisse falsch: {boss}")
    pir = [g for g in s["enemies"] if g["enemy"] == "Piratenkutter" and g["kind"] == "kampf"]
    check(pir and pir[0]["outcomes"].get("entkommen") == 1 and pir[0]["outcomes"].get("gegner_entkommen") == 1,
          "Flucht/Gegner entkommen nicht gezählt")
    check(any(g["enemy"] == "?" or g["kind"] == "?" for g in s["enemies"]), "Kampf ohne Art fehlt")
    wrack = [g for g in s["events"] if g["id"] == "wrack_frachter"]
    check(wrack and wrack[0]["count"] == 3 and wrack[0]["hull_avg"] == -2 and wrack[0]["crew_gained"] == 1,
          f"Ereignis falsch: {wrack}")
    check(s["crew"]["lost"] == 5 and s["crew"]["away_dead"] == 1 and s["crew"]["away_failed"] == 1,
          f"Crew-Verluste falsch: {s['crew']['lost']}")
    f = s["fuel"]
    check(f["distress_total"] == 3 and f["zero_stations"] == 2 and f["lost_at_zero"] == 2, f"Treibstoff falsch: {f}")

    text = report(s)
    for part in ("ERGEBNISSE", "TEUERSTE GEGNER", "TEUERSTE EREIGNISSE", "CREW-VERLUSTE", "TREIBSTOFF-ENGPÄSSE"):
        check(part in text, f"Abschnitt {part} fehlt")
    check("Keine Runs" in report(analyze([])), "leerer Bericht falsch")
    json.dumps(s, ensure_ascii=False)
    check(parse_run({"entries": [{"battles": "kaputt", "events": None}]}, "x") is not None, "unvollständige Station")
    caused = parse_run({"entries": [{"crew_lost": ["A", "B"], "crew_causes": {"A": "entern"}}]}, "x")
    cs = analyze([caused])["crew"]
    check(dict(cs["causes"]) == {"Enterer": 1, "unbekannt": 1}, f"Todesursachen falsch: {cs['causes']}")
    check(parse_run([1, 2], "x") is None and parse_run({"foo": 1}, "x") is None, "Fremddaten als Protokoll gelesen")

    if errors:
        for e in errors:
            print("FEHLER:", e)
        return 1
    print(f"Selbsttest ok ({len(runs)} Protokolle aus {FIXTURES.relative_to(REPO)})")
    return 0


# --- Start ------------------------------------------------------------------


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Wertet Hullbound-Run-Protokolle (user://runlogs) aus.")
    ap.add_argument("pfade", nargs="*", help="Protokolldateien oder Ordner (Standard: Godot-Datenordner)")
    ap.add_argument("--modus", help="nur dieser Modus (jagd, endlos)")
    ap.add_argument("--schwierigkeit", help="nur diese Schwierigkeit (leicht, normal, schwer)")
    ap.add_argument("--schiff", help="nur dieses Startschiff (z. B. frachter)")
    ap.add_argument("--csv", metavar="DATEI", help="je Station eine Zeile als CSV (Trenner ;) schreiben")
    ap.add_argument("--json", action="store_true", help="Auswertung als JSON ausgeben statt Text")
    ap.add_argument("--top", type=int, default=10, help="Zeilen in den Ranglisten (Standard 10)")
    ap.add_argument("--selftest", action="store_true", help="Selbsttest mit tools/runlog_fixtures")
    args = ap.parse_args(argv)
    if args.selftest:
        return selftest()

    paths = args.pfade
    if not paths:
        paths = [str(d) for d in default_dirs() if d.is_dir()]
        if not paths:
            print("Kein Protokollordner gefunden. Gesucht:\n  " + "\n  ".join(map(str, default_dirs())), file=sys.stderr)
            return 1
    runs, problems = load_runs(find_files(paths))
    for p in problems:
        print("Warnung:", p, file=sys.stderr)
    runs = select(runs, args.modus, args.schwierigkeit, args.schiff)
    filters = ", ".join(f"{k}={v}" for k, v in (("Modus", args.modus), ("Schwierigkeit", args.schwierigkeit),
                                                ("Schiff", args.schiff)) if v)
    s = analyze(runs)
    if args.csv:
        write_csv(runs, args.csv)
    if args.json:
        print(json.dumps(s, ensure_ascii=False, indent=1))
    else:
        sys.stdout.write(report(s, args.top, filters))
        if args.csv:
            print(f"\nCSV geschrieben: {args.csv}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
