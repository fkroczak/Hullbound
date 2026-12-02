---
name: logs-pruefen
description: Geteilte Run-Protokolle von Hullbound aus der Google Tabelle holen und auswerten. Verwenden, wenn der Nutzer „Logs prüfen“, „Protokolle prüfen“, „sind Logs eingegangen?“ o. ä. sagt.
---

# Logs prüfen

Spieler können Run-Protokolle anonym teilen (`game/scripts/core/run_share.gd`). Sie landen über ein
Google Formular in der Google Tabelle **„Hullbound Runlogs (Antworten)“** (Spalten `Zeitstempel`, `log`).

## Ablauf

1. Tabelle über den **Google-Drive-Connector** finden:
   `search_files` mit `title contains 'Hullbound Runlogs' and mimeType = 'application/vnd.google-apps.spreadsheet'`
   (bekannte ID: `15ejZHjAZNkPnA7aU9QgKHZeeBhLzOyR6qfE6WRn4kg4`).
   Ist kein Drive-Connector verbunden: dem Nutzer sagen, er soll ihn in claude.ai verbinden, oder die
   Tabelle als CSV herunterladen und hochladen.
2. Als CSV laden: `download_file_content` mit `exportMimeType: text/csv`. Die Datei wird lokal gespeichert.
3. Auswerten: `python3 tools/runlog_report.py <pfad.csv>` (entpackt `gz1:` selbst).
   Für Teilmengen `--modus jagd|endlos`, `--schwierigkeit …`.
4. Antwort auf Deutsch, kurz:
   - Anzahl Runs gesamt und **neu seit der letzten Prüfung** (Zeitstempel der Spalte `Zeitstempel`;
     die letzte Prüfung steht unten in dieser Datei).
   - Plattform/Version aus `client` im Log, wenn auffällig.
   - Wichtigste Befunde fürs Balancing (Siegquote je Modus/Schwierigkeit, Todesursachen, teuerste
     Gegner und Ereignisse, Treibstoff-Engpässe). Bei wenigen Runs sagen, dass es noch keine Aussage trägt.
   - Konkrete Vorschläge nur, wenn die Daten sie stützen.
5. Den Zeitstempel des neuesten ausgewerteten Eintrags unten unter „Letzte Prüfung“ eintragen und
   committen, damit die nächste Prüfung „neu“ erkennt.

Protokolle sind anonym; trotzdem keine Rohdaten ins Repo committen.

## Letzte Prüfung

- 02.12.2026 20:46:14 (4 Runs)
