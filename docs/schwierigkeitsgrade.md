# Schwierigkeitsgrade

Alle Stellschrauben der fünf Stufen an einem Ort. Zum Anpassen der Prozentzahlen und Werte.
Stand: 1. Dezember 2026. Alle Zahlen sind am Code und an den Daten geprüft.

**Wo ändern:** `game/data/loadout.json`, Schlüssel `difficulties`. Jede Stufe ist ein Eintrag (`leicht`, `normal`, `schwer`, `sehr_schwer`, `wahnsinn`). Die Reihenfolge dort ist die Reihenfolge im Menü. Fehlt ein Schlüssel, gilt der Grundwert aus dem Code (`RunState.difficulty().get(…)`, `Loadout.budget`).

## 1. Haupttabelle

Leere Zellen (–) = Grundwert. „Schwer“ ist die Stufe ohne Abweichungen (das frühere Normal).

| Schlüssel | Leicht | Normal | Schwer | Sehr schwer | Wahnsinn | Grundwert |
| --- | --- | --- | --- | --- | --- | --- |
| `points` | 14 | 15 | 14 | 17 | 12 | 14 |
| `enemy_hull` | −5 | −2 | – | +3 | +6 | 0 |
| `enemy_depth` | −3 | −1 | – | +2 | +4 | 0 |
| `scrap_gain` | 1.3 (+30 %) | 1.15 (+15 %) | – | 0.85 (−15 %) | 0.7 (−30 %) | 1.0 |
| `start_fuel` | +3 | +1 | – | −1 | −2 | 0 |
| `enemy_repair_speed` | 0.7 (−30 %) | 0.8 (−20 %) | – | – | 1.2 (+20 %) | 1.0 |
| `front_step` | – | – | – | – | 0.12 (+20 %) | 0.1 |
| `price_factor` | – | – | – | – | 1.25 (+25 %) | 1.0 |
| `boss_shield_bonus` | −2 | −2 | – | – | 2 (+1 Schicht) | 0 |
| `hunter_damage` | – | – | – | – | 2.0 (×2) | 1.0 |
| `flee_factor` | – | – | – | – | – | 1.0 |
| `own_record` | – | – | – | – | ja | nein |

### Was jede Stellschraube bewirkt

| Schlüssel | Wirkung | Grundwert kommt aus | Hinweis |
| --- | --- | --- | --- |
| `points` | Startpunkte für Schiff, Crew, Waffen und Perks. Übrige Punkte werden zu je 5 Rohstoffen (`leftover_scrap`). | `Loadout.budget` (14) | Der Standardstart (Frachter, Pulslaser, Schwerlaser, 2 Menschen) kostet **11 Punkte**. |
| `enemy_hull` | Hülle aller Gegner +/−: normale Gegner, Jäger und Bosse. | 0 | Absolut, nicht in Prozent. |
| `enemy_depth` | Gegnerstufe +/− (wählt Schiffe, Zusatzwaffen, Schilde und Beute aus `stages` in `enemies.json`). | 0 | Wirkt auch auf Entern (ab welcher Stufe Gegner entern). Nicht auf Jäger und Bosse. |
| `scrap_gain` | Faktor auf alle Rohstoffe aus Beute und Ereignissen. | 1.0 | Wird mit `scrap_gain` 1.15 aus `data/run.json` multipliziert, siehe Abschnitt 2. |
| `start_fuel` | Treibstoff beim Start +/−. | 0 | Mindestens 1 Treibstoff bleibt immer. |
| `enemy_repair_speed` | Faktor auf das Tempo der Gegner-Crew beim Löschen, Flicken und Reparieren. | 1.0 | Wird mit `repair_speed` 0.9 aus `enemies.json` multipliziert. |
| `front_step` | Vorrücken der Jägerfront je Sprung (Kartenbreite 0..1). | `FRONT_STEP` = 0.1 (`run_state.gd`) | Auch Notsignal und Landung lassen die Front einen Schritt vorrücken. |
| `price_factor` | Faktor auf Preise bei Händler (Treibstoff, Hülle, Waffen, Crew, Module, Bots) und Reparaturstation. | 1.0 | Nicht auf den Systemausbau im Schiffsausbau. Ergebnis wird gerundet. |
| `boss_shield_bonus` | Zusätzliche Schildbalken der Bosse. 2 Balken = 1 Schicht. Negativ hebt den eigenen `shield_bonus` eines Bosses auf (nie unter die Schilde des Schiffs). | 0 | Gerade Zahlen verwenden, sonst bringt der Balken keine ganze Schicht. Leicht/Normal −2: Die Hornisse hat dort nur 1 Schicht (Run-Protokoll: Normal-Run mit Startwaffen scheiterte an ihr, Dezember 2026). |
| `hunter_damage` | Faktor auf den Hüllenschaden am eigenen Schiff, nur im Kampf gegen die Jäger. | 1.0 | Systemschaden, Feuer und Lecks bleiben gleich. |
| `flee_factor` | Faktor auf die Fluchtchance normaler Gegner, gekappt auf die Obergrenze. | 1.0 | Neu, noch in keiner Stufe gesetzt. Siehe Abschnitt 3. |
| `own_record` | Eigener Rekord dieser Stufe im Hauptmenü. | nein | Kein Einfluss auf das Spiel. |

Text und Name der Stufe stehen in `name` und `text`. Die Effektliste im Menü baut `scripts/view/loadout_view.gd` aus den Werten.

## 2. Abgeleitete Werte je Stufe

Diese Werte bestimmen das Spielgefühl. Sie sind aus den Daten berechnet.

### Ressourcen und Front

| Wert | Leicht | Normal | Schwer | Sehr schwer | Wahnsinn | Rechnung |
| --- | --- | --- | --- | --- | --- | --- |
| Start-Treibstoff | 9 | 7 | 6 | 5 | 4 | `start_fuel` 6 (`run.json`) + Stufe |
| Rohstoff-Faktor gesamt | ×1,50 | ×1,32 | ×1,15 | ×0,98 | ×0,81 | 1.15 (`run.json`) × `scrap_gain` |
| Übrige Punkte beim Standardstart | 3 (15 Rohst.) | 4 (20) | 3 (15) | 6 (30) | 1 (5) | `points` − 11 |
| Reparaturtempo Gegner-Crew | 0,63 | 0,72 | 0,90 | 0,90 | 1,08 | 0.9 × `enemy_repair_speed` (1 = wie eigene Crew) |
| Preis 1 Treibstoff / Hülle +5 (Händler) | 3 / 8 | 3 / 8 | 3 / 8 | 3 / 8 | 4 / 10 | `shop` in `run.json` × `price_factor` |
| Jägerfront erreicht den Ausgang nach | 11–12 Sprüngen | 11–12 | 11–12 | 11–12 | 9–10 | siehe unten |
| `hunt_jumps()` (Jäger-Hülle wächst danach) | 10 | 10 | 10 | 10 | 9 | ⌈10 × 0.1 / `front_step`⌉ |

**Zur Front:** Sie startet bei x = −0,12 (`FRONT_START`) und rückt je Sprung um `front_step` vor. Der Ausgang liegt bei x = 0,98, die Front ist um ±0,025 gewellt (`FRONT_WAVE`). Darum erreicht sie den Ausgang je nach Karte einen Sprung früher oder später. Ein Weg vom Start zum Ausgang ist 5–8 Sprünge lang (`MIN_PATH`/`MAX_PATH` in `star_map.gd`). Auf Wahnsinn bleiben damit 1–5 Sprünge Spielraum für Umwege, Händler und Ereignisse, sonst 3–7.

`hunt_jumps()` zählt nur für die Jäger: Ab dem Sprung danach bekommt die Jäger-Fregatte je Sprung 2 Hülle mehr (`hull_per_late_jump`).

### Normale Gegner je Sektor (Jagd)

Gegnerstufe = Spalte auf der Karte (1–9 bei Kampfknoten) + 3 je Sektor (`depth_per_sector`) + `enemy_depth`, mindestens 0. Hülle = Schiffshülle + Stufen-`hull_bonus` + 2 je Sektor (`hull_per_sector`) + `enemy_hull`.

| Sektor | Leicht | Normal | Schwer | Sehr schwer | Wahnsinn |
| --- | --- | --- | --- | --- | --- |
| 1: Stufe / Hülle | 0–6 / 9–13 | 0–8 / 12–24 | 1–9 / 14–26 | 3–11 / 17–29 | 5–13 / 20–32 |
| 2: Stufe / Hülle | 1–9 / 11–23 | 3–11 / 14–26 | 4–12 / 16–28 | 6–14 / 19–33 | 8–16 / 24–36 |
| 3: Stufe / Hülle | 4–12 / 13–25 | 6–14 / 16–30 | 7–15 / 20–32 | 9–17 / 23–35 | 11–19 / 26–38 |
| 4: Stufe / Hülle | 7–15 / 17–29 | 9–17 / 20–32 | 10–18 / 22–34 | 12–20 / 25–37 | 14–22 / 30–42 |

Was die Stufen bedeuten (`stages` in `enemies.json`):

| Ab Stufe | Neu |
| --- | --- |
| 0 | Kutter (70 %), Plünderer (30 %); Beute 8–12 Rohstoffe |
| 4 | auch Schwerer Kutter |
| 6 | Plünderer entern (`boarding.ships`) |
| 7 | auch Kanonenboot, +2 Hülle |
| 10 | Durchschlaglaser dazu; Schwere Kutter entern |
| 14 | +4 Hülle, Enterkommandos mit 3 Leuten |
| 18 | **zweite Schildschicht** |
| 22 | Torpedo statt Durchschlaglaser, +6 Hülle |

Folgen: Auf Wahnsinn kommen Kanonenboote in Sektor 1 ab Spalte 3, ein Durchschlaglaser ab Spalte 6. Zwei Schildschichten kommen auf Wahnsinn ab Sektor 3 (Spalte 8–9) und in Sektor 4 ab Spalte 5. Auf Schwer und Sehr schwer nur in Sektor 4 ganz rechts (Spalte 9 bzw. 7–9). Auf Leicht und Normal nie.

### Bosse

Hülle = Schiffshülle + `hull_bonus` des Bosses + `enemy_hull`. Schildbalken = Schiff + `shield_bonus` des Bosses + `boss_shield_bonus` (2 Balken = 1 Schicht). Die Sektor-Zuschläge der normalen Gegner gelten für Bosse nicht.

| Boss (Sektor) | Leicht | Normal | Schwer | Sehr schwer | Wahnsinn |
| --- | --- | --- | --- | --- | --- |
| Rotzahn (1): Hülle / Schichten | 21 / 1 | 24 / 1 | 26 / 1 | 29 / 1 | 32 / **2** |
| Schleier (2): Hülle / Schichten | 21 / 1 | 24 / 1 | 26 / 1 | 29 / 1 | 32 / **2** |
| Hornisse (3): Hülle / Schichten | 23 / **1** | 26 / **1** | 28 / 2 | 31 / 2 | 34 / **3** |
| Flaggschiff (4): Hülle / Schichten | 27 / 2 | 30 / 2 | 32 / 2 | 35 / 2 | 38 / **3** |

Das Flaggschiff trägt zusätzlich einen Torpedo und füllt mit dem Faltkern ab 50 % Hülle die Schilde und dann alle 20 s erneut. Rotzahn holt ab 33 % Hülle Torpedo und Salvenlaser heraus.

### Jäger-Fregatte

Hülle = 22 + 2 je Sektor + `enemy_hull`, eine Schildschicht, ab Sektor 2 ein Durchschlaglaser. Nach `hunt_jumps()` je Sprung +2 Hülle.

| Sektor | Leicht | Normal | Schwer | Sehr schwer | Wahnsinn |
| --- | --- | --- | --- | --- | --- |
| 1 | 17 | 20 | 22 | 25 | 28 |
| 2 | 19 | 22 | 24 | 27 | 30 |
| 3 | 21 | 24 | 26 | 29 | 32 |
| 4 | 23 | 26 | 28 | 31 | 34 |
| Hüllenschaden am eigenen Schiff | ×1 | ×1 | ×1 | ×1 | **×2** |

## 3. Gegner-Flucht (neu)

Fällt die Hülle eines normalen Gegners auf 25 % oder weniger, entscheidet er sich **einmal** mit der Fluchtchance zur Flucht. Springt er weg, gibt es keine Beute.

- **Wo:** `game/data/enemies.json`, Schlüssel `flee`: `hull` = 0.25 (Schwelle), `chance_by_sector` = [0.15, 0.35].
- **Regel:** Sektor 1 nimmt den ersten Wert, Sektor 2 den zweiten. Der **letzte Wert gilt für alle weiteren Sektoren und ist die Obergrenze.**
- **Schwierigkeit:** Chance × `flee_factor` (Grundwert 1), danach auf die Obergrenze gekappt.
- **Nie:** Jäger, Bosse und der Prolog-Späher.
- **Code:** `RunState.enemy_flee_chance()`, `RunState.enemy_flee_hull()`; `ship_screen.gd` gibt beides an `Battle`.

| Sektor | Leicht | Normal | Schwer | Sehr schwer | Wahnsinn |
| --- | --- | --- | --- | --- | --- |
| 1 | 15 % | 15 % | 15 % | 15 % | 15 % |
| 2 | 35 % | 35 % | 35 % | 35 % | 35 % |
| 3 | 35 % | 35 % | 35 % | 35 % | 35 % |
| 4 | 35 % | 35 % | 35 % | 35 % | 35 % |

Noch setzt keine Stufe `flee_factor`, darum ist die Tabelle überall gleich.

**Achtung beim Anpassen:** Wegen der Obergrenze wirkt ein `flee_factor` über 1 nur in Sektor 1 (höchstens bis 35 %, also bis Faktor 2,33). Soll Wahnsinn ab Sektor 2 öfter fliehen lassen, muss der letzte Wert in `chance_by_sector` steigen. Das ändert die Obergrenze für alle Stufen. Die anderen Stufen gleicht man dann mit `flee_factor` unter 1 aus. Beispiel: `chance_by_sector` [0.15, 0.35, 0.5], Wahnsinn `flee_factor` 1.4, alle anderen 0.7 bis 1.

## 4. Weitere Stellschrauben für alle Stufen

Diese Werte gelten für jede Stufe gleich. Sie verschieben das ganze Spiel.

| Was | Wo | Wert |
| --- | --- | --- |
| Rohstoff-Faktor | `data/run.json` `scrap_gain` | 1.15 (+15 %) |
| Start-Treibstoff / -Rohstoffe | `data/run.json` `start_fuel`, `start_scrap` | 6 / 10 |
| Händlerpreise | `data/run.json` `shop` | Treibstoff 3, Hülle +5 für 8 |
| Reparaturstation | `data/run.json` `repair_station` | 1 je Hülle, 2 je System, +5 Hülle für 5 |
| Gildenrabatt / schlechter Ruf | `data/run.json` `guild_discount`, `bad_reputation_markup` | −25 % / +15 % |
| Kaperung | `data/run.json` `capture` | Beute ×1,5, +2 Treibstoff, 50 % Chance auf eine Waffe |
| Beute je Gegnerstufe | `data/enemies.json` `stages[].reward` | 8–12 bis 16–24 Rohstoffe, 0–2 Treibstoff |
| Beute-Zuschlag je Sektor | `data/enemies.json` `scrap_per_sector` | +2 Rohstoffe |
| Boss-Beute | `data/enemies.json` `boss.list[].reward` | 24–32 bis 30–40 Rohstoffe, 2–5 Treibstoff |
| Jäger-Beute | `data/enemies.json` `hunter.reward` | 4–8 Rohstoffe |
| Reparaturtempo Gegner | `data/enemies.json` `repair_speed` | 0.9 (−10 %) |
| Entern | `data/enemies.json` `boarding` | Plünderer ab Stufe 6, Schwerer Kutter ab 10, 2 Leute (ab Stufe 14: 3); Bosse ab Sektor 2 mit 2 Kommandos |
| Elite-Gegner (nur Endlos) | `data/enemies.json` `elite` | Stufe +4, Hülle +6 (+1 je Sektor), +1 Schildbalken, Beute ×1,6, +1 Treibstoff |
| Trefferwirkung der Waffen | `data/weapons.json` `system`, `fire`, `breach` | Chancen je Treffer auf Systemschaden, Feuer, Hüllenbruch |
| Ausweichen | `scripts/core/ship_state.gd` `EVASION_PER_ENGINE_BAR`, `MAX_EVASION` | 8 % je Antriebsbalken, höchstens 60 % |
| Knotenarten | `scripts/core/star_map.gd` `TYPE_WEIGHTS` | Kampf 45 %, Ereignis 42 %, leer 13 % |

Eine feste Trefferchance gibt es nicht. Ob ein Schuss trifft, entscheidet nur das Ausweichen des Ziels.

## 5. Wie schlagbar ist Wahnsinn?

**Kurz:** Vermutlich schlagbar, aber nur mit passender Startauswahl, viel Erfahrung und Glück mit Karte und Händlern. Mit der Standardauswahl droht in Sektor 1 eine Wand.

### Was wir wissen und was nicht

- Es gibt **keine aussagekräftige Simulation.** Der Bot steuert keine Crew. Seit dem bleibenden Schaden sagen seine Ergebnisse nichts mehr aus (`game/README.md`, Abschnitt Balance).
- Es gibt **noch keine Testspiel-Daten** für Wahnsinn.
- Die Einschätzung unten ist darum eine **Vermutung aus den Werten**, keine Messung.

### Einschätzung aus den Werten

| Faktor | Wahnsinn | Zum Vergleich: Schwer |
| --- | --- | --- |
| Startpunkte | 12: Standardstart (11) und 1 Punkt übrig. Keine Perks, keine dritte Person. | 14: 3 Punkte übrig |
| Treibstoff beim Start | 4 | 6 |
| Sprünge bis zum Ausgang überrannt | 9–10 | 11–12 |
| Rohstoffe | ×0,81, Preise +25 % | ×1,15, Preise normal |
| Gegner Sektor 1 | Hülle 20–32, Kanonenboote ab Spalte 3, Durchschlaglaser ab Spalte 6 | Hülle 14–26, keine Zusatzwaffen |
| Rotzahn (Sektor 1) | Hülle 32, **2 Schildschichten** | Hülle 26, 1 Schicht |
| Flaggschiff (Sektor 4) | Hülle 38, **3 Schildschichten**, Torpedo, Faltkern | Hülle 32, 2 Schichten |
| Jäger | Hülle 28–34, doppelter Hüllenschaden | Hülle 22–28, normaler Schaden |

Etwas Ausgleich gibt es: Höhere Gegnerstufen zahlen mehr Grundbeute (Stufe 10–13 bringt 13–19 statt 8–12 Rohstoffe vor dem Faktor). Unterm Strich bleibt trotzdem weniger zum Ausbauen, obwohl man mehr ausbauen müsste.

**Grobe Spanne (Vermutung):** Geübte Spieler, die das Spiel kennen und auf Durchschlag oder Torpedo bauen, gewinnen vielleicht **5–15 %** der Runs. Durchschnittliche Spieler eher **unter 5 %**. Mit der Standardauswahl liegt die Quote vermutlich nahe 0, weil Rotzahn die erste Wand ist. Das ist für eine „Wahnsinn“-Stufe als Ziel vertretbar, wenn sie mit guter Auswahl schlagbar bleibt.

### Prüfung gegen „kein No-win-Szenario“

Die Regel aus `game/README.md`: Jeder Gegner muss mit gutem Spiel schlagbar sein; der Sprung ist der Notausgang. Zwei Gegnerschildschichten sind mit 6 Reaktorbalken kaum zu knacken (4 von 30 Siegen).

Beim Boss hilft der Notausgang nicht: Der Boss steht am Ausgang, und ohne Sieg geht es nicht in den nächsten Sektor. Fliehen kostet Treibstoff, und die Front rückt nach.

| Risiko | Warum | Möglicher Hebel |
| --- | --- | --- |
| **1. Rotzahn in Sektor 1 mit 2 Schichten** | Das Startschiff hat Reaktor 8, 3 Waffenbalken und keine Waffe mit Durchschlag. Pulslaser und Schwerlaser müssen genau gleichzeitig treffen, damit überhaupt ein Schuss durchkommt. Vor Sektor 1 lässt sich kaum ausbauen (wenig Rohstoffe, Preise +25 %). Das ist genau der Fall, den die README-Regel ausschließt. | `boss_shield_bonus` erst ab Sektor 3 wirken lassen (braucht Code) oder auf Wahnsinn ganz weglassen und dafür `enemy_hull` der Bosse erhöhen. Oder im Menütext klar sagen: Torpedo oder Durchschlaglaser mitnehmen (12 Punkte reichen für Torpedo + Pulslaser + 1 Person). |
| **2. Flaggschiff in Sektor 4 mit 3 Schichten** | 6 Schildbalken, Faltkern füllt die Schilde alle 20 s, dazu Torpedo und Hülle 38. Ohne mehrere Durchschlagwaffen oder Torpedos und Reaktor deutlich über 12 wohl nicht zu knacken. Hornisse in Sektor 3 hat ebenfalls 3 Schichten. | Schildbonus für Bosse auf 1 Schicht begrenzen oder Faltkern auf Wahnsinn nur die Räume tauschen lassen, nicht die Schilde füllen. Am echten Spiel prüfen. |
| **3. Treibstoff, Front und Jäger zusammen** | 4 Treibstoff, die Front ist nach 9–10 Sprüngen am Ausgang, der kürzeste Weg ist 5–8 Sprünge lang. Wer eingeholt wird, trifft auf Fregatten mit 28–34 Hülle und doppeltem Hüllenschaden. Ein einziger Umweg zum Händler kann den Run beenden. Wenig Rohstoffe bedeuten auch: kaum Ausbau gegen die zweiten Schildschichten ab Sektor 3. | `start_fuel` auf −1 statt −2 oder `front_step` 0.11 statt 0.12 (dann 10–11 Sprünge). `hunter_damage` 1.5 statt 2.0. |

Weitere kleinere Punkte: Plünderer entern auf Wahnsinn fast überall schon in Sektor 1 (ab Stufe 6). Gegner-Crews reparieren schneller als die eigene (1,08).

### So misst man es

1. Wahnsinn-Runs im echten Spiel spielen. Jeder Run schreibt ein Protokoll nach `user://runlogs/run-<Zeit>.json` (die letzten 20 bleiben). Es enthält die Startauswahl samt Schwierigkeit, jeden Kampf mit Ausgang, Hülle, Treibstoff und Rohstoffe je Station sowie Ergebnis und Ursache.
2. Die Protokolle mit `tools/runlog_report.py` auswerten; es gibt die Siegquote je Modus und Schwierigkeit aus. Geteilte Protokolle der Spieler landen in der Google Tabelle „Hullbound Runlogs (Antworten)“; „Logs prüfen“ holt und wertet sie aus (`.claude/skills/logs-pruefen/SKILL.md`).
3. Worauf achten: In welchem Sektor endet der Run, und woran (Rotzahn, Flaggschiff, Jäger, Treibstoff)? Wie viele Rohstoffe hatte man vor dem Boss? Welche Startauswahl gewinnt?
4. Faustregel zum Nachsteuern: Enden mehr als die Hälfte der Wahnsinn-Runs an Rotzahn, ist Risiko 1 ein No-win-Fall und `boss_shield_bonus` muss für Sektor 1 weg.

### Erste geteilte Wahnsinn-Runs (2.12.2026): Jägerfront

4 Runs (Android, 0.3.32), alle Jagd auf Wahnsinn, alle verloren, **alle durch die Jäger-Fregatte** (3× Sektor 1, 1× Sektor 2; Frachter 3×, Schlepper 1×). Die Karten wurden aus den Seeds in Godot nachgebaut und jeder Sprung mit der Lage der Front verglichen.

| Run | Wie eingeholt |
| --- | --- |
| 1 | 2. Sprung **seitwärts** (x 0,09 → 0,09), Front schon bei 0,12 |
| 2 | **Landung** auf einem Planeten bei x 0,22: Landen rückt die Front einen Sprung vor (0,14 → 0,26) |
| 3 | Sektor 1 knapp geschafft (am Boss Front 0,04 dahinter), in Sektor 2 nach 4 Sprüngen eingeholt |
| 4 | Fünf Sprünge nach rechts, aber mit kleinen Schritten; Planet bei x 0,49, Front 0,50 |

Befund: Die Fregatte selbst ist nicht der Fehler, sie ist die Strafe fürs Eingeholtwerden – und die ist auf Wahnsinn sicher tödlich. Die Front ist nach 9 Sprüngen am Boss, der kürzeste Weg hat 7: **2 Sprünge Spielraum**, eine Landung kostet einen davon. Eingeholt trifft man in Sektor 1 auf 28 Hülle, 3 Waffen und doppelten Hüllenschaden; der Frachter hat 30 Hülle. Keiner der 4 Kämpfe endete mit Flucht oder Sieg (Ø −28,5 Hülle je Kampf). Bestätigt Risiko 3 oben. Ob der Spieler die Warnung „Jäger holen dich hier ein!“ auf der Karte gesehen hat, zeigen die Protokolle nicht; die Meldung „Die Jäger rücken einen Sprung vor“ beim Landen kommt erst danach.

Mögliche Änderungen (**zurückgestellt**, Entscheidung Spielleiter 2.12.2026: erst mehr Runs abwarten):

1. Vor dem Landen warnen, wenn die Landung die Front über das Schiff schiebt (empfohlen; ändert das Balancing nicht).
2. Fregatte auf Wahnsinn in Sektor 1 abschwächen: `hunter_damage` 1.5 statt 2.0 oder nur 2 Waffen, damit Flucht möglich bleibt.
3. Mehr Spielraum: `front_step` 0.11 statt 0.12 (10 statt 9 Sprünge).

Noch nicht belastbar: 4 Runs, vermutlich ein Spieler, nur Wahnsinn. Nächster Schritt: Runs auf Normal und weitere Wahnsinn-Runs abwarten, dann entscheiden.

### Fünfter geteilter Run (3.12.2026): Flucht und Notsignal

1 neuer Run (Android, 0.3.33), Jagd auf Wahnsinn mit dem Schlepper (Bordkanone, Brandkanone, 2 Menschen). Verloren in Sektor 1 nach 4 min, **erstmals nicht durch die Jäger**, sondern durch einen Schweren Kutter.

| Station | Typ | Was geschah | Hülle | Treibstoff | Rohstoffe |
| --- | --- | --- | --- | --- | --- |
| 1 | Händler | 2 Treibstoff gekauft (Start: 36 Hülle, 4 Treibstoff, 15 Rohstoffe) | – | +2 | −12 |
| 2 | Kampf | „Falsche Flagge“: friedlich gelöst | – | −1 | – |
| 3 | Kampf | Schwerer Kutter: **Flucht** | **−28** | −1 | – |
| 4 | Planet | „Die doppelte Welt“ | – | −1 | – |
| 5 | Reparatur | Ankunft mit 8 Hülle, 3 Rohstoffen, leerem Tank → Notsignal → „Piraten antworten“ (Schwerer Kutter) → zerstört | −8 | −3 | – |

Befund: Die Kette ist Flucht → kaum Hülle → Tank leer → Notsignal → Kampf. Die Flucht kostete 28 der 36 Hülle; das Notsignal brachte dann einen Kampf, der mit 8 Hülle nicht zu gewinnen war. Die Reparaturstation half nicht, weil die Rohstoffe beim Händler in Treibstoff gegangen waren. Bestätigt Risiko 3 (Treibstoff, Front und Jäger zusammen) von der Treibstoffseite: Auf Wahnsinn reichen 4 Treibstoff kaum, und der Ausweg Notsignal endet bei wenig Hülle tödlich.

Stand nach 5 Runs (Prüfung 4.12.2026): 5× Jagd/Wahnsinn, 0 Siege; 4× Jäger-Fregatte, 1× Schwerer Kutter nach Notsignal; 4× Sektor 1, 1× Sektor 2. Weiter nicht belastbar (nur Wahnsinn, vermutlich ein Spieler). Die zurückgestellten Änderungen oben bleiben zurückgestellt; zusätzlich zu beobachten:

- Wie teuer Fluchten auf Wahnsinn sind (hier −28 Hülle gegen einen normalen Kampfgegner in Sektor 1).
- Ob „Piraten antworten“ bei sehr wenig Hülle ein No-win-Fall ist. Möglicher Hebel: Gewicht von `notsignal_piraten` senken, wenn die Hülle niedrig ist, oder eine Ausweichoption (Rohstoffe/Fracht abgeben) anbieten.
