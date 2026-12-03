# Entscheidungen Dezember 2026 (Nachtarbeit Entern, Prolog, Bosse)

Jede Entscheidung mit Begründung und wo man sie ändert. Abschnitte mit „(Rückfrage)“ hat der Spielleiter vorab beantwortet, der Rest wurde beim Umsetzen entschieden.

## Vorgaben aus den Rückfragen (1.12.2026)

| Thema | Entscheidung |
| --- | --- |
| Prolog-Form (Rückfrage) | Begehbare Planetenkarte in Draufsicht, gleiche 14-px-Kacheln und Crew-Steuerung wie an Bord |
| Prolog und Tutorial (Rückfrage) | Der Prolog ersetzt das Tutorial: Planet → zurück zum Schiff → Kampf gegen Jäger-Späher → erster Sprung. Menüpunkt PROLOG, beim ersten Start angeboten, überspringbar |
| Story-Namen (Rückfrage) | Sterbende Veyari-Xenophysikerin **Ssael Varen**; Ziel ist das HQ des **Konkordats der Spezies** auf der Station **Haven Prime**; der Antrieb der Jäger heißt **Faltkern** |
| Planeten im Run (Rückfrage) | Mischform: Ereigniskette mit Spezies-Optionen, 1–2 Stufen als kurze begehbare Karte aus Bausteinen. Landen kostet in der Jagd einen Frontschritt |
| Bosse (Rückfrage) | S1 Piratenkönigin „Rotzahn“ (Phasen mit Waffenwechsel), S2 Schmugglerkreuzer „Schleier“ (Tarnung, entert), S3 Jäger-Träger „Hornisse“ (ruft Jäger-Drohnen), S4 Flaggschiff mit Faltkern (Phase 2, Selbstzerstörung, Finale mit zwei Enden) |
| Spielraum (Rückfrage) | Werte und Kleinigkeiten frei entscheiden, hier dokumentieren; Logikfehler direkt beheben, mit Test |
| Git (Rückfrage) | Ein Branch, ein Commit je Schritt, ein PR am Ende; nichts gemergt, kein APK-Release ausgelöst |

## Behobene Logikfehler

| Fehler | Ursache | Lösung |
| --- | --- | --- |
| Im Kampf kein Fluchtsprung möglich, obwohl der Antrieb geladen und das Cockpit besetzt ist | `RunState.can_jump_to` verlangte `not needs_battle()`, am Kampfknoten ist das während des Kampfs immer wahr; die Karte zeigte darum kein erreichbares Ziel | `can_jump_to(id, flight)`: Die Karte weiß über `MapView.in_flight`, dass sie aus dem Kampf geöffnet wurde. Test `test_flight_target_reachable_during_battle` |

## Umsetzung (Überblick)

| Teil | Abschnitt unten | Stand |
| --- | --- | --- |
| Logikfehler im Bestand | Logikfehler-Prüfung | 8 Fehler behoben, 4 Grenzfälle entschieden |
| Entern Schritte 2–5 | Entern Schritte 2–5 | umgesetzt; Reparaturbots, Einzelauswahl beim Beamen und Kith’ra-Kaperschiff offen |
| Prolog (ersetzt Tutorial) | Prolog und Planetenkarte | umgesetzt, automatischer Durchlauf `game/tests/drive_prolog.gd` |
| Run-Protokoll | Run-Protokoll und Kleinentscheidungen | umgesetzt (`user://runlogs/`) |
| Bosse je Sektor, Finale | Bosse je Sektor | umgesetzt; eigene Sprites umgesetzt (siehe „Eigene Grafiken für Bosse, Drohnen und Planetenobjekte“), Beute-Balancing offen |
| Planeten im Run | Planeten im Run | umgesetzt, 6 Ketten; Planeten-Scan und Sprites offen |
| Zusammenspiel | Integrations-Prüfung | geprüft, Fehler behoben |
| Faltantrieb / Systemerkundung | `docs/konzept-faltantrieb.md` | nur Konzept |

## Logikfehler-Prüfung

Durchgesehen: `run_state.gd`, `ship_state.gd`, `ship_system.gd`, `battle.gd`, `weapon.gd`, `ship_screen.gd`, `save_game.gd`, `game.gd`, `loadout.gd`, `loadout_view.gd`, `shop_panel.gd`, `ship_panel.gd`, `map_view.gd`, `event_book.gd`, `star_map.gd`, `data/*.json`. Jeder behobene Fehler hat einen Test in `game/tests/run_tests.gd` (Ausnahme: reine Bildschirmabläufe in `ship_screen.gd`, die die Tests ohne Fenster nicht erreichen; dort ist das Verhalten beschrieben und mit einem Start der Schiffsszene ohne Fehler geprüft).

| Fehler | Ursache | Lösung | Test |
| --- | --- | --- | --- |
| Jäger hinter der Front an einem Kampfknoten besiegt: danach Stillstand, kein Sprung, kein Notsignal (erst nach Neustart der App kam der alte Gegner) | Der Sieg über die Jäger markierte den Knoten nicht als erledigt; `needs_battle()` blieb wahr, aber der Bildschirm startete keinen Kampf | Sieg über die Jäger erledigt den Knoten (außer am Boss): Die Jäger haben das System besetzt, der alte Gegner ist weg | `test_hunter_win_on_battle_node_does_not_block` |
| Jäger am Boss-Ausgang besiegt: der Boss wartete, aber kein Kampf begann (gleicher Stillstand) | `_battle_over` ging immer in Ruhe | Wartet danach noch ein Gegner, beginnt der Kampf sofort; das Siegesbanner sagt dann nicht mehr „dann SPRUNG“ | Bildschirmablauf (`ship_screen.gd`, `_battle_over`) |
| Sprung oder Karte während der Zerstörungs- bzw. Wegsprung-Animation des Gegners: Der Sieg wurde als Flucht verbucht (keine Beute), danach lief `finish_battle` ein zweites Mal am neuen Knoten (Beute oder sogar „Sektor geschafft“ am falschen Ort) | Mit der neuen Flucht-Regel war die Karte im Kampf erreichbar, auch wenn `battle.outcome` schon feststand | `_battle_decided()`: SPRUNG wird abgelehnt und die Karte ist nur zum Ansehen, bis der Kampf aufgelöst ist | Bildschirmablauf (`_on_jump_requested`, `_open_map`) |
| Kampf am geschafften Ausgang (Piraten nach dem Notsignal): keine Flucht möglich | Fluchtziele gibt es nach dem Boss nicht mehr (`not sector_cleared`), der Sektorsprung verlangte „kein Kampf“ | `can_leave_sector(flight)`: Mit geladenem Antrieb führt die Flucht in den nächsten Sektor | `test_flight_from_battle_at_cleared_exit_leaves_sector` |
| Fluchtzustand (`fleeing`) blieb nach einem Sektorwechsel stehen | `_setup_sector` setzte ihn nicht zurück | Zurücksetzen im neuen Sektor | im selben Test |
| Notsignal am geschafften Boss-Ausgang, „Piraten antworten“: es kam noch einmal das Boss-Flaggschiff | `enemy_spec` richtete sich nur nach dem Knotentyp „boss“ | Ein Ereigniskampf (`pending_battle`) am Boss-Knoten nimmt die normalen Gegnerstufen | `test_distress_battle_at_boss_exit_is_no_boss` |
| Hinweis „Kein Treibstoff für den Sprung: Notsignal senden“ mitten im Kampf, obwohl das Notsignal im Kampf gesperrt ist | Hinweistext kannte den Kampf nicht | Im Kampf: „Kein Treibstoff: Flucht unmöglich“ (Karte und Kartenhinweis) | Bildschirmtext |
| Cockpit besetzt, aber zerstört: Knopf und Hinweis sagten „Jemand muss ins Cockpit“, die Infozeile „Antrieb lädt“ | Beide Fälle liefen über denselben Grund „Pilot?“; die Infozeile prüfte nur, ob jemand sitzt | Eigene Texte „Cockpit zerstört · erst reparieren“ (Knopf, Karte, Infozeile), englische Übersetzungen ergänzt | Bildschirmtext, `tools/i18n_check.py` |

### Geprüft, kein Fehler

- Flucht vor dem Boss: Boss bleibt am Ausgang (nicht `cleared`), nach Rücksprung wartet er wieder; Jäger und Boss fliehen nie
- Sprungkosten: Treibstoff wird genau einmal je Sprung abgebucht (`_pay_jump`), Treibstoffrecycler spart ihn; Ereignis- und Händlerkosten werden vor dem Kauf geprüft (`_can_pay`), Ressourcen gehen nie unter 0 (`_apply` klemmt)
- Händler: angezeigte Preise und Kaufprüfung nutzen dieselbe Funktion (`_price`, `shop_can_*`); Verkauf (50 %) liegt unter dem Kauf mit Gildenrabatt (75 %), also kein Endlosgewinn; die letzte Waffe lässt sich nicht verkaufen
- Energie bei beschädigtem Reaktor: Verteilung nach `POWER_PRIORITY`, gewünschte Energie kehrt nach der Reparatur zurück; Waffen nur, wenn die ganze Waffe Strom hat
- Crew-Tod beim Laufen, Reparieren, Kämpfen: `_hurt` entfernt aus Crew und Nahkampf, Konsolen werden neu besetzt; ganze Crew tot beendet den Run auch während eines Sprungs (`_pass_ship_time`)
- Feuer, Lecks, Luft: Feuer erlischt unter 12 % Luft, Schleusen und Lecks ziehen Luft, offene Türen gleichen aus; Medbay heilt nur eigene Crew und nicht die Petrani
- Speichern: nie im Kampf oder Sprung (`Game.can_save`), Dialoge werden samt Kontext gespeichert; ein Dialog ohne Kontext (oder umgekehrt) wird beim Laden verworfen
- Jägerfront: rückt nur bei Sprüngen vor (nicht beim Notsignal), erreicht den Boss frühestens nach 11 Sprüngen; Aufträge hinter der Front verfallen
- Ereignisse: jedes Ereignis hat mindestens eine Option ohne Kosten und Bedingung (kein Dialog, aus dem man nicht herauskommt)
- Startauswahl: Punkte, Grenzen und Freischaltungen werden beim START noch einmal vollständig geprüft (`Loadout.problems`)
- Überlagerungen: Ereignisdialog und Karte liegen über allen Knöpfen, ein offener Dialog sperrt Sprung und Ausbau

### Unklar, Entscheidung nötig

- **Entschieden (siehe „Run-Protokoll und Kleinentscheidungen“):** ~~Notsignal ohne Zeitkosten~~ – Ein Notsignal kostet nichts und rückt die Front nicht vor; wer bei „Um Treibstoff bitten“ (+1) landet, kann beliebig oft funken. Vorschlag: In der Jagd kostet ein Notsignal einen Frontschritt (passt zu „Zeit als Preis“ im GDD).
- **Entschieden:** ~~Alle Waffen ins Lager~~ – Im Schiffsausbau lassen sich alle Waffen einlagern; der nächste Kampf ist dann nur durch Flucht zu überstehen. Vorschlag: mindestens eine Waffe muss eingebaut bleiben.
- **Entschieden:** ~~Treibstoff gegen Hülle beim letzten Treibstoff~~ – Händler und Reparaturstation tauschen auch den letzten Treibstoff gegen Hülle. Das ist erlaubt (Notsignal bleibt), könnte aber eine Warnung vertragen.
- **Crew anheuern ohne freie Kachel:** Händler zieht die Rohstoffe vor dem Einsteigen ab; scheitert das Einsteigen, wären sie weg. Mit höchstens 8 Personen und mehr freien Kacheln derzeit nicht erreichbar, nur zur Kenntnis.
- **Für Entern Schritt 2:** Enterer (`ShipState.intruders`) werden nicht gespeichert und bleiben nach Kampfende an Bord; beim Kampfende bzw. Sprung sollte festgelegt werden, was mit ihnen passiert.

## Entern Schritte 2–5

Umgesetzt in `game/scripts/core/boarding.gd` (neu), `battle.gd`, `ship_state.gd`, `run_state.gd`, `ship_screen.gd` und den Ansichten; Tests am Ende von `game/tests/run_tests.gd` (Abschnitt „Entern Schritte 2–5“), Rauchtest `game/tests/smoke_boarding.gd`.

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Teleporterraum der Gegner | Plünderer: Reaktorraum (1×3) geteilt in Teleporter oben (1×1) und Reaktor (1×2). Schwerer Kutter: Reaktorraum (2×2) geteilt in Reaktor oben und Teleporter unten (je 2×1). Die neue Wand zeichnet `ShipView` (`wall` im Raum), die Sprites bleiben | Schiffs-Sprites neu zu erzeugen braucht shapely und rsvg, die hier fehlten; die Räume werden ohnehin je Gegner neu verteilt | `data/ships/pluenderer.json`, `piraten_kutter_schwer.json`; für neue Sprites `tools/artgen/ship_enemies.py` anpassen |
| Teleporterraum ohne Entern | Heißt „Lager“ und hat kein System | Gleicher Grundriss für alle Plünderer, nur wer entert, bekommt den Teleporter | `RunState.equip_boarding` |
| Wer entert | Plünderer ab Stufe 6, Schwerer Kutter ab 10 (Stufe = Fortschritt wie `from_jump`), Bosse ab Sektor 2; Jäger nie | Wie im GDD; „Stufe“ als Gegnerfortschritt gelesen | `boarding` in `data/enemies.json` |
| Größe der Kommandos | 2 Leute, ab Stufe 14 drei; Bosse 2 Kommandos, ab Sektor 3 je 3 Leute | GDD „2, später 3“; Bosse sollen länger Druck machen | `party`, `party_large`, `large_from_depth`, `boss_waves`, `boss_large_from_sector` |
| Takt | Gegner-Teleporter lädt 18 s; neues Kommando erst, wenn das vorige tot ist; Enterer warten zusätzlich zur Crew im Teleporterraum | Nie zwei Kommandos gleichzeitig, auf dem Handy beherrschbar | `Boarding.ENEMY_CHARGE_TIME` |
| Vorwarnung | Zielraum (zufällig Waffen, Schilde oder Reaktor, heil bevorzugt) blinkt 2 s rot; Auto-Pause greift (wenn an) | GDD | `Boarding.WARNING_TIME`, `TARGETS` |
| Teleporter getroffen | Einmal beschädigt, bleibt er für den ganzen Kampf aus, auch nach Reparatur | GDD „wird er getroffen, bleiben weitere aus“; ein gezielter Treffer soll sich lohnen | `Boarding.enemy_teleporter_ok` |
| Sabotage | 1 Stufe je 4 s, danach zum nächsten heilen System (kürzester Weg, bei Gleichstand Waffen, Schilde, Reaktor, Teleporter, Antrieb …) | GDD; Nähe zuerst, damit Enterer nicht quer durchs Schiff rennen | `ShipState.SABOTAGE_TIME`, `SABOTAGE_PRIORITY` |
| Lebenserhaltung der Gegner | Kein eigener Raum: Die vorhandene Luftnachfüllung (`oxygen_regen`) fällt aus, wenn der Reaktor ganz zerstört ist | Kein Platz für einen weiteren Raum ohne neue Sprites; Luft und Ersticken wirken trotzdem in beide Richtungen | `ShipState._update_oxygen` |
| Gegner-Crew | Namen aus den Namenslisten der Spezies (keine Dopplung mit der eigenen Crew); Piraten 4:2:1:1 Mensch/Kith’ra/Ormok/Androide, Jäger 3:2:1 Androide/Mensch/Veyari | GDD „benannte Crew mit Spezies“; Jäger technischer | `crew` in `data/enemies.json` |
| Abwehr durch Gegner | Bei Enterern an Bord laufen alle außer dem Piloten zum ersten Enterer, danach zurück an ihren Platz | Gegner sollen sich wehren, aber nicht steuerlos werden | `Battle._enemy_defend` |
| Enterer beim Kampfende | Sie ergeben sich und verschwinden, egal wie der Kampf endet (auch bei Flucht). Nie Enterer nach dem Kampf, beim Sprung oder im Spielstand | Hinweis des Logikfehler-Agenten; einfachste Lösung ohne Speicherformat für Enterer | `Boarding.on_battle_end`, `ShipState.end_combat` |
| Eigener Teleporter: Bedienung | Knopf TELEPORTER über der Türleiste (unten rechts), schickt alle, die im Teleporterraum stehen (bis zur Kapazität), keine Einzelauswahl; TELEPORTER erneut = abbrechen | Weniger Tippen auf dem Handy; Auswahl geschieht, indem man Leute in den Raum schickt | `ship_screen.gd` (`_on_teleporter_pressed`) |
| Außenteam drüben | Handelt selbst wie Gegner-Enterer (kämpfen, sabotieren, weiterziehen), keine Befehle drüben | Eine zweite Schiffssteuerung wäre auf dem Handy zu fummelig | `ShipState._intruder_ai` |
| Während Leute drüben sind | Knopf heißt ZURÜCKBEAMEN, kein zweites Hinüberbeamen, bis alle zurück sind | Einfacher Zustand, klare Anzeige | `ship_screen._update_teleporter_button` |
| Leute drüben bei Kampfende | Kaperung: kommen zurück. Zerstörung, Selbstzerstörung, Flucht, Gegner springt weg: verloren (Infozeile nennt Namen) | GDD (Zerstörung); Flucht wie in FTL | `Boarding.on_battle_end` |
| Crew tot? | Die eigene Crew gilt erst als tot, wenn auch niemand mehr drüben ist | Wer drüben ist, kann zurückbeamen | `ShipState.is_crew_dead` |
| Teleporter-Preis und Stufen | 50 Rohstoffe, Stufe 2 für 30, Stufe 3 für 60 im Schiffsausbau; 50 % der Händler ab Sektor 2 | GDD „ca. 50“ | `modules`, `systems.teleporter` in `data/upgrades.json` |
| Teleporter als Beute | 15 % nach gewonnenen Ereignis- und Auftragskämpfen ab Sektor 2, nur wenn er eingebaut werden kann | GDD „selten aus Aufträgen“; Auftragskämpfe laufen als Ereigniskämpfe | `quest_chance`, `RunState._quest_module_bonus` |
| Kith’ra-Kaperschiff | Nicht umgesetzt (das Schiff gibt es noch nicht) | – | später in `data/loadout.json` |
| Kaperung | Ganze Crew an Bord tot = gekapert (vorher „Sieg – Besatzung ausgeschaltet“). Beute: Rohstoffe ×1,5, +2 Treibstoff, 50 % eine Gegnerwaffe | GDD | `capture` in `data/run.json` |
| Selbstzerstörung | Jäger und Bosse 10 s nach Crew-Tod; danach normaler Sieg mit Boss- bzw. Jägerbeute | GDD | `Boarding.SELF_DESTRUCT_TIME` |
| Tutorial-Hinweis | Kein Tutorial-Schritt (der Prolog ersetzt das Tutorial), sondern eine längere Infozeile beim ersten Enterkommando, das zugleich den Lexikoneintrag freischaltet | Vorgabe | `ship_screen._on_boarding_event` |
| Lexikon | Neuer Reiter TECHNIK mit Enterkommandos, Teleporter, Kaperung, Droiden-Bay | Mechaniken nachlesbar | `data/codex_tech.json` |
| Droiden-Bay | Modul ab Sektor 2 (40 % der Händler, 45 Rohstoffe), je Energiebalken ein Abwehrbot (höchstens 2, Stufe 2 für 25); Bot 60 LP, Kampfwert 3, nur im Kampf unterwegs; zerstörte Bots kosten beim Händler 15 | GDD: zuerst Abwehrbots, Reparaturbots folgen später | `modules.droiden`, `ShipState.BOT_*` |
| Spielstand | Version 7 (`module_rooms`, `bot_stock`, Händlermodule) | Neue Daten | `save_game.gd` |

**Offen:** ~~Reparaturbots der Droiden-Bay; Einzelauswahl fürs Hinüberbeamen; Befehle an das Außenteam drüben~~ (umgesetzt, siehe „Entern, Module, Sensoren, Planeten, Bosse“); Gegner-Teleporter als eigener Raum im Sprite (artgen).

## Run-Protokoll und Kleinentscheidungen

### Run-Protokoll (`game/scripts/core/run_log.gd`)

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Einheit | Ein Eintrag je Station: Start, jeder Sprung (`sprung`), jeder Sektorsprung (`sektor`). Er enthält Ziel-Knoten und Typ, Ereignis-IDs, Auftrag, Notsignal, Kämpfe (Gegnername, Art jaeger/boss/ereignis/kampf, Ausgang) und die Änderungen an Hülle, Treibstoff, Rohstoffen sowie verlorene/gewonnene Crew (Namen) | Zeigt direkt, an welcher Station was verloren ging; Kampf und Reparatur danach landen in derselben Station | `RunLog.begin/note/close`, Aufrufe in `RunState.jump_to`, `leave_sector`, `_open_event`, `finish_battle`, `send_distress` |
| Sprungkosten | Gehören zur neuen Station (Eintrag beginnt vor dem Bezahlen) | Treibstoff je Station = Sprung + was dort passiert | `RunState.jump_to` |
| Ende | Ergebnis, Ursache („Hülle zerstört (Gegner)“, „Crew tot“, „alle Sektoren geschafft“), Start-/Endzeit, gespielte Sekunden (nur laufendes Spiel, ohne Pausen, Dialoge, Karte) | GDD: „woran der Run endete“ | `RunState.finish_log` |
| Speicherort | `user://runlogs/run-<Zeit>.json`, lesbares JSON mit Einrückung; nur die letzten 20 bleiben | Kein Netzwerk; auf Android über `adb pull` bzw. den App-Datenordner erreichbar | `RunLog.DIR`, `RunLog.KEEP` |
| Spielstand | Das Protokoll läuft im Spielstand mit (Version 8). Ältere Stände beginnen ein neues Protokoll ab dem geladenen Stand, markiert mit `partial: true` | Unterbrochene Runs sollen vollständig protokolliert werden | `SaveGame.VERSION`, `from_dict` |
| Prolog/Tutorial | Wird abgeschlossen, aber nicht geschrieben | Kein Balancing-Wert, keine Fremddateien | `_run_log_summary` in `ship_screen.gd` (`Game.tutorial`) |
| Anzeige | Run-Ende-Banner: „Größte Verluste:“ mit bis zu 3 Zeilen (zuerst gestorbene Crew, dann die Stationen mit dem meisten Hüllenverlust) und „Protokoll: <Datei>“ | Kurz genug fürs Banner; Details stehen in der Datei | `RunLog.biggest_losses`, `ship_screen.gd` |
| Abgebrochene Runs | Wer einen gespeicherten Run durch einen neuen ersetzt, bekommt kein Protokoll für den alten | Seltener Fall, hielte den Code einfach | offen |

### Kleinentscheidungen aus der Logikfehler-Prüfung

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Notsignal | Kostet in der Jagd einen Frontschritt (wie ein Sprung). Steht das Schiff danach hinter der Front, antworten die Jäger: Kampf statt Ereignis, Hinweis „Die Jäger haben das Notsignal gehört!“. Im Endlos-Modus unverändert; Kartenhinweis nennt „(Front +1)“ | Kein endloses Funken ohne Preis; passt zu „Zeit als Preis“ | `RunState.send_distress`, `_on_distress` in `ship_screen.gd` |
| Letzte Waffe | Im Schiffsausbau bleibt mindestens eine Waffe eingebaut (LAGER-Knopf ausgegraut, Hinweis „Eine Waffe muss eingebaut bleiben“) | Ohne Waffe bliebe im nächsten Kampf nur die Flucht | `ShipState.store_weapon`, `ship_panel.gd` |
| Letzter Treibstoff gegen Hülle | Bleibt erlaubt, das Angebot bekommt den Zusatz „· letzter Treibstoff!“ (beim Händler in Warnfarbe), sobald danach kein Sprung mehr bezahlbar ist; gilt für Händler und Reparaturstation | Spieler soll sich bewusst stranden können (Notsignal), aber nicht aus Versehen | `RunState._warn_last_fuel` |
| Auto-Pause nach der Enterkommando-Warnung | Geprüft: Sie verhält sich wie jede Auto-Pause. Antippen einer freien Stelle, Pause-Knopf/Leertaste oder ein Befehl an gewählte Crew läuft weiter; Crew oder Waffe wählen hält an; Türen und Schleusen umschalten lässt die Pause stehen (so lassen sich in Ruhe mehrere Türen schließen). Neu ist nur der Hinweis „AUTO-PAUSE · Tippen: weiter“, solange nichts gewählt ist | Der Fehlerbericht stammte aus dem Rauchtest, der nicht tippt; im Spiel fehlte nur der Hinweis | `_apply_pause` in `ship_screen.gd`; Rauchtest `game/tests/smoke_autopause.gd` |

## Prolog und Planetenkarte

| Entscheidung | Warum | Ändern in |
| --- | --- | --- |
| Prolog in zwei Teilen: begehbare Planetenkarte Keth-4, danach an Bord (Energie, Türen, Kampf, Sprung, Karte) | Vorgabe „begehbare Karte“ und „Prolog ersetzt Tutorial“; die Schiffsschritte des alten Tutorials bleiben erhalten | `scripts/planet_screen.gd` (`STEPS`), `TutorialCoach.SHIP_STEPS` |
| An der Rettungskapsel werden die Bordtätigkeiten geübt: Brand vor der Luke löschen, verklemmte Luke aufbrechen, Leck in der Kapsel flicken (danach strömt Luft nach), Heilen an einer Medkit-Station am Landeplatz | Nutzerwunsch; dieselben Befehle wie an Bord | `data/planets/keth4.json` (`*`, `+`, `X`, `H`, `air_rect`) |
| Reihenfolge erzwungen durch die Karte: Der Brand liegt auf der einzigen Kachel vor der Luke, Ssael liegt hinter Luke und Leck | Erst wenn Brand gelöscht und Luke offen ist, erreicht man sie (Wunsch); kein Sonderskript nötig | `keth4.json` |
| Regeln wie im Schiff: Feuerschaden, Löschtempo, Flickzeit, Ersticken, Medbay-Heilung (Stufe 2) und Aufbrechzeit kommen aus den Konstanten von `ShipState` | Lernen auf dem Planeten gilt an Bord; ShipState selbst ist an Räume, Systeme und Energie gebunden, darum eigene schlanke Logik mit denselben Zahlen | `PlanetState` (Konstantenblock) |
| Vereinfachungen gegenüber dem Schiff: Feuer breitet sich nicht aus und hängt nicht von der Luft ab; Luft gibt es nur im Innenraum der Kapsel (draußen atembar); Giftgas 8 LP/s für Atmende | Prolog soll lesbar bleiben; Planeten-Ereignisse im Run können das später verschärfen | `PlanetState` |
| Im Prolog stirbt niemand (mindestens 1 LP); der Countdown (75 s) endet nur mit Warnung | Ein Einstieg, der scheitern kann, frustriert | `PlanetState.protected`, `planet_screen.gd` (`ALARM_TIME`) |
| Verletzungen vom Planeten kommen mit an Bord, aber mindestens 60 % LP | Beim Test kam eine Figur mit 1 LP in den Kampf und starb; Folgen ja, Tod im Prolog nein | `Prolog.MIN_HP_SHARE` |
| Erster Gegner: neuer **Jäger-Späher** (Hülle 10, ein Pulslaser, ein Schildbalken), Kampf beginnt erst mit dem Hinweis „Feindkontakt“; die Nachbarknoten sind ruhig | Passt zur Story (Jäger-Alarm), schwach genug für den Einstieg; kein zufälliger zweiter Kampf | `data/ships/jaeger_spaeher.json`, `scripts/core/prolog.gd`, `RunState.scripted_enemy` |
| Menüpunkt PROLOG statt TUTORIAL; beim allerersten Start ohne Spielstand ein Kasten „Prolog spielen / Überspringen“ (Merker `user://prolog.json`) | Vorgabe | `title_screen.gd`, `Game.prolog_offered` |
| Planetenkarten aus Zeichenraster; Zufallskarten aus Bausteinen (Start, je 2 Mittelstücke aus Gas/Höhle/Wrack/Kristalle, Ziel) mit garantiertem Durchgang (Test über 30 Seeds) | Vorbereitung für Planeten-Ereignisse im Run (Mischform); noch nicht im Run eingebaut | `data/planets/blocks.json`, `PlanetState.generate` |
| Grafik prozedural im View mit Farben der festen Palette, Crew und Ssael aus den vorhandenen Sprites (Veyari liegend), Schiff als verkleinerte Schiffsgrafik | Schneller als neue Sprites über `tools/artgen`, sieht im Stil passend aus; bei Bedarf später durch Sprites ersetzen | `scripts/view/planet_view.gd` |
| Story: Lexikon-Reiter GESCHICHTE mit 16 Fragmenten (Prolog, drei Logbücher von Ssael Varen als Fundstücke, abgefangener Jäger-Funk, je Sektor 2–4, drei Bosse, zwei Enden). Sektor-Fragmente schalten sich beim Erreichen des Sektors frei; Boss- und End-Fragmente sind angelegt, ihre Freischaltung gehört zu den Bossen und zum Finale | Nutzerwunsch „Story erweitern“; Fragmente bleiben über Runs hinweg | `data/story.json`, `ship_screen._discover`, GDD „Prolog und Story-Bogen“ |
| Verschwörung: Auf dem Kristall stehen auch Namen aus dem Konkordat (Direktor Hal-Imre, eine Werft des Konkordats beliefert die Jäger) | Gibt den Bossen und dem Finale eine Entscheidung mit Gewicht (übergeben oder zerstören) | `data/story.json` |
| Lexikon mit vier Reitern: Reiter schmaler (56 px), „Entdeckt x/y“ nur, wenn daneben Platz ist | GESCHICHTE und TECHNIK (Entern) beide behalten | `codex_view.gd` |

Prüfen: `godot --headless --path game --script res://tests/run_tests.gd` (Planeten- und Prolog-Tests am Ende) und `xvfb-run godot --path game --script res://tests/drive_prolog.gd -- <ordner>` spielt den ganzen Prolog automatisch durch und speichert Bildschirmfotos (Beispiele in `docs/bilder/prolog/`).

**Offen:** eigene Sprites für Kapsel, Gas und Medkit; Musik eigens für den Prolog (jetzt „Signal im Nebel“, ab dem Alarm „Schatten der Jäger“).

## Bosse je Sektor

Umgesetzt nach der Vorgabe aus den Rückfragen. Werte stehen in `game/data/enemies.json` (`boss.list`) und `game/data/ships/boss_*.json`, die Logik in `game/scripts/core/boss_mechanic.gd`.

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Bossschiffe | Vier eigene Schiffsdateien als eingefärbte Varianten vorhandener Grundrisse (Rotzahn = Kanonenboot, Schleier = Schwerer Kutter, Hornisse und Flaggschiff = Jäger-Fregatte) | Jeder Boss hat damit einen eigenen Lexikon-Eintrag, aber keine neuen Sprites | `data/ships/boss_*.json` (`tint`, `sprite`); eigene Sprites später über `tools/artgen` |
| Rotzahn | 26 Hülle. Phase 2 bei 66 %: 2 Brandkanonen + Bordkanone; Phase 3 bei 33 %: Torpedo + Salvenlaser. Neue Waffen starten halb geladen | Der Wechsel soll sofort spürbar sein; Torpedos erst ganz am Ende, weil Sektor 1 sonst zu hart ist | `boss.list[0].mechanic.phases` |
| Schleier | 24 + 2 Hülle, Waffen Pulslaser, Schwerlaser, Bordkanone; Tarnung 6 s alle 25 s. „Nicht anvisierbar“ heißt: Ziele bleiben gesetzt, die Waffen halten aber das Feuer (bleiben geladen); Schüsse, die während der Tarnung einschlagen, weichen mit +60 % zusätzlich aus | Ziele zu löschen wäre auf dem Handy lästig; geladene Waffen feuern direkt nach der Tarnung, das belohnt Timing | `boss.list[1].mechanic` |
| Schleier entert | Über das vorhandene Entern-System (Teleporterraum des Schweren Kutters, Bosse entern ab Sektor 2) | Kein Sonderfall nötig | `boarding` in `enemies.json` |
| Hornisse | 28 Hülle, 2 Schildschichten. Hangar als eigener Raum (Reaktorraum der Fregatte geteilt, mit gezeichneter Wand). Erste Drohne nach 12 s, dann alle 30 s, höchstens 2 zugleich; eine Drohne schießt 4-mal im Abstand von 4,5 s (1 Schaden) und kehrt dann um. 3 Schaden im Hangar: keine neuen Drohnen (nicht reparierbar) | Drohnen als zusätzliche Schüsse statt eigener Schiffe: wenig Code, klar lesbar. Der Hangar ist die Strategie, die der Spieler finden soll | `boss.list[2].mechanic` |
| Drohnengrafik | Keine eigene Drohnenfigur; ihre Schüsse kommen von oberhalb bzw. unterhalb des Trägers, beim Start blinkt „JÄGER-DROHNE“ am Hangar | Zeitrahmen; eigenes Sprite wäre ein guter nächster Schritt | `_on_fire` und `_on_boss_event` in `ship_screen.gd` |
| Flaggschiff Faltkern | Echter Raumtausch statt umgeleiteter Ziele: `ShipLayout.shuffle_systems` mitten im Kampf, die Crew bekommt die neuen Konsolen als Heimatplatz und läuft hin. Erste Faltung bei 50 % füllt die Schilde, danach alle 20 s erneut ohne Schildbonus. 32 Hülle, 2 Schildschichten, Waffen Durchschlaglaser, Schwerlaser, Pulslaser + Torpedo | Funktionierte ohne Umbau, weil alle Systemabfragen den Raum jedes Mal neu suchen; die Ziele des Spielers zeigen danach auf andere Systeme, das ist der gewünschte Effekt | `boss.list[3].mechanic` (`at`, `refold`) |
| Bossfunk | Funkspruch beim Erscheinen 6 s in der Infozeile, mit Alarmton | Kurze Texte passen in die Infozeile, kein neuer Dialog nötig | `intro` in `boss.list` |
| Story-Fragmente | Sieg über Rotzahn, Schleier und Hornisse schaltet `boss_*` frei; das Ende schaltet `ende_konkordat` bzw. `ende_zerstoert` frei. Das Flaggschiff hat kein eigenes Fragment (das Finale erzählt es) | Texte aus `data/story.json` des Prolog-Agenten übernommen, nichts doppelt angelegt | `story` in `boss.list`, `_ending_text` in `ship_screen.gd` |
| Finale | Ereignis `finale` (Pool `finale`) mit zwei Optionen; neuer Effekt `ending` setzt `RunState.ending` und beendet den Run als „geschafft“. Endbanner je Ende | Nutzt das Ereignissystem, dadurch speichert es auch mitten im Dialog | `data/events.json#finale` |
| Endlos-Modus (*überholt, siehe „Endlos-Modus ohne Bosse“*) | Ausgang ist jetzt auch im Endlos-Modus ein Boss (reihum, Sektor 5 = Rotzahn), +4 Hülle je Sektor über dem eigenen, +2 Schildbalken (1 Schicht) je vollem Durchlauf; kein Finale. Alte Spielstände behalten ihren Ausgang bis zum nächsten Sektor | Vorgabe; gibt dem Endlos-Modus den fehlenden Druck | `hull_per_sector`, `shield_per_cycle` in `boss` |
| Beute | Wie bisher für alle Bosse 20–30 Rohstoffe, 3–4 Treibstoff | Unverändert, Balancing nach Testspielen | `boss.reward` |
| Spielstand | Kein neues Format: Bosszustand lebt nur im Kampf (dort wird nie gespeichert), `ending` nur am Run-Ende | Version bleibt | – |

Prüfen: Tests am Ende von `game/tests/run_tests.gd` (Phasen, Tarnung, Drohnen, Faltkern, Finale, Endlos-Zyklus) und `godot --headless --path game --script res://tests/smoke_bosses.gd` (alle vier Bosse und das Finale im Schiffsbildschirm).

**Offen:** eigene Sprites für die Bosse und die Drohnen; Balancing erst nach echten Testspielen; ~~Bossbeute je Boss verschieden; der Hangar könnte als reparierbares System angelegt werden~~ (umgesetzt, siehe unten).

## Planeten im Run

Planeten-Ereignisketten mit begehbaren Stufen (Mischform aus den Rückfragen). Ketten stehen in `game/data/planet_events.json`, die Logik in `RunState` (Abschnitt „Planeten“), die begehbare Stufe in `scripts/view/away_mission.gd` auf der vorhandenen Planetenkarte (`PlanetState`, `PlanetView`).

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Planeten auf der Karte | Neuer Knotentyp `planet`, 2 je Sektor (einer links, einer rechts der Mitte), umgewandelt aus Ereignis- oder Leer-Knoten; auf der Karte sichtbar (Kugel mit Ring, Schild „PLANET“) | Planeten sollen planbar sein wie Händler; eigener Zufall, damit Karte und übrige Ereignisse gleich bleiben | `RunState.PLANETS_PER_SECTOR`, `_place_planets` |
| Landen kostet Zeit | Effekt `land`: in der Jagd rückt die Front einen Sprung vor (Text „Die Jäger rücken einen Sprung vor“), im Endlos-Modus nichts. Ist der Planet danach von der Front überrollt, greifen am Ende der Kette die Jäger an | Vorgabe GDD („Landen kostet einen Frontschritt“); die alte Regel „jede zweite Landung“ gab es im Code nicht | Effekt `land` in `RunState._apply` |
| Ketten | 6 Ketten mit je 4–5 Stufen: Singende Kristallwelt (Petrani, Veyari), Die doppelte Welt (Veyari, Androide; Faltkern), Depot der Jäger (Androide, Kith’ra; Konkordats-Werft), Absturz im Nebelwald (Ormok; Bote des Konkordats, Crew), Ruinen im Dschungel (Kith’ra, Ormok; Waffe), Giftmond (Petrani, Androide; Treibstoff) | Jede Spezies hat mindestens eine eigene Option; 3 Ketten tragen die Story weiter | `game/data/planet_events.json` |
| Story-Fragmente | 3 neue Fragmente im Kapitel „Planeten“: `planet_echo`, `planet_depot`, `planet_bote` über den neuen Effekt `story` | Planeten erzählen die Verschwörung (Werft des Konkordats beliefert die Jäger) zwischen den Sektor-Fragmenten | `game/data/story.json` |
| Begehbare Stufe | Outcome-Feld `walk {middle, goal, next, fail}`: Karte aus Bausteinen per Seed (Seed, Sektor, Knoten, Sprung). Erst Team wählen (1–3 Leute, Vorauswahl: die ersten drei), dann Ziel (Fundstelle oder Person) erreichen und zurück zum Landeplatz | Gleiche Steuerung wie im Prolog, kein neues System | `AwayMission`, `RunState._start_away` |
| Ende eines Außeneinsatzes | Erfolg, wenn das Ziel erreicht ist und alle Lebenden am Landeplatz stehen. ZURÜCK beendet sofort (das Shuttle holt alle ab): mit Fund als Erfolg, ohne als Abbruch (`fail`). Alle tot = Abbruch | Abbruch jederzeit möglich (Vorgabe); ZURÜCK nach dem Fund spart den Rückweg, weil der Rückweg selbst wenig Entscheidungen hat | `AwayMission._back`, `_step` |
| Tod und Verletzung | Anders als im Prolog: Gas, Feuer und Luftmangel töten. LP des Teams kommen an Bord, Tote sterben an Bord (`ship.hurt`), Nachricht über dem nächsten Ereignistext. Petrani und Androiden atmen nicht und gehen durchs Gas | Vorgabe; macht Spezies-Wahl fürs Team wichtig | `RunState.finish_away` |
| Fundstücke | Kisten (`L`) auf der Karte: je 3 Rohstoffe (mit Rohstoff-Faktor) | Kleiner Anreiz, Umwege zu gehen | `RunState.PLANET_FIND_SCRAP` |
| Neue Bausteine | Mittelstücke `glutfeld` (Brände, Kisten), `truemmer` (Kisten), `gasspalte`; Zielstücke `ueberlebende` (Person hinter Luke), `ruine` (Fund hinter Luke, Brand) | Mehr Abwechslung; jede Kombination ist durchgängig (Test) | `game/data/planets/blocks.json` |
| Luke als Zwischenziel | Tippt man ein Ziel hinter einer verriegelten Luke an, läuft die Figur vor die Luke und bricht sie auf (vorher: Figur blieb stehen oder lief außen an die Wand) | Ohne das wirkte die Planetenkarte kaputt; gilt auch im Prolog | `PlanetState.order_move`, `_door_approach` |
| Kartenbreite | Breitere Karten als der Bildschirm (2–3 Mittelstücke auf 384 px Breite) scrollen: Die Karte folgt der gewählten bzw. zuletzt befohlenen Figur, Ziehen verschiebt sie | Querformat-Handys sind breiter, schmale Fenster brauchen es trotzdem | `AwayMission._follow`, `_gui_input` |
| Run während des Einsatzes | `RunState.away` sperrt wie ein offener Dialog Sprung, Kampf, Notsignal und Ausbau; das Schiff steht. Gespeichert wird der Zustand vor dem Betreten der Karte (`away` im Spielstand); nach dem Laden beginnt die Stufe neu (gleiche Karte) | Kein Speichern mitten auf der Karte nötig, kein Ausnutzen | `SaveGame` (Feld `away`, ohne neue Version: fehlt es, ist es leer) |
| Run-Protokoll | Landung als `landed`, Außeneinsatz als `away {success, found, team, dead}` an der Station | Balancing nach Testspielen (Vorgabe) | `RunState._apply`, `finish_away` |
| Prolog: „Pilot?“ beim Start an Bord | Nicht geändert. Mara steht beim Start im Cockpitraum und setzt sich nach dem ersten Infokasten von selbst an die Konsole. Ein Versuch, sie direkt an die Konsole zu setzen, ließ den automatischen Prolog-Durchlauf beim Aufladen des Sprungantriebs hängen | Der kurze „Pilot?“-Moment stört kaum; der Prolog erklärt das Cockpit im Schritt „Weg hier“ | `Prolog.ship_run` |

Prüfen: `godot --headless --path game --script res://tests/run_tests.gd` (Planeten-Tests nach den Prolog-Tests) und der Rauchtest `godot --headless --path game --script res://tests/smoke_planet.gd` (mit `xvfb-run` und Ordner nach `--` speichert er Bildschirmfotos, siehe `docs/bilder/planeten/`).

**Offen:** eigene Grafiken für Kisten, Kristallader und Wrack auf der Planetenkarte; ~~die Sensorstufe zeigt noch nichts über den Planeten vorab~~ (Planeten-Scan umgesetzt, 3 Ketten und 5 Bausteine dazu, siehe unten); weitere Ketten und Bausteine nach Testspielen; ~~der Grund für den hängenden Prolog-Durchlauf mit Mara an der Konsole ist nicht untersucht~~ (gefunden, siehe „Prolog-Hänger, Gegner-Flucht, Crew-Liste“).

## Integrations-Prüfung

Nach dem Zusammenführen aller Teile (Logikfehler, Entern 2–5, Prolog, Run-Protokoll, Bosse, Planeten im Run) gezielt die Stellen geprüft, an denen sich die getrennt gebauten Systeme berühren. Szenarien als Logik-Probe im Kopf der Tests durchgespielt (Kaperung von Bossen, Tarnung und Teleporter, Module in Erweiterungsräumen, Tod auf dem Planeten, Speichern/Laden im Finale), dazu alle vier Rauchtests.

| Fehler | Ursache | Lösung | Test |
| --- | --- | --- | --- |
| Lexikon auf schmalen Bildschirmen (Tablet 4:3, Breite ~292): die vier Reiter lagen über dem Titel bzw. links außerhalb des Bilds, SCHIFFE war nicht mehr antippbar | Mit dem dritten und vierten Reiter (GESCHICHTE, TECHNIK) reicht die Titelzeile erst ab ~370 Pixel Breite; die Reiter waren fest rechtsbündig gesetzt | Passen sie nicht neben „LEXIKON“, bekommen sie eine eigene Zeile darunter (Breite angepasst), Liste und Eintrag rücken nach unten (`HudStyle.codex_tabs_need_own_row`) | `test_codex_tabs_fit_on_narrow_screen` |
| Rauchtest Entern brach mit SCRIPT ERROR ab, wenn der Kampf vor dem letzten Schritt schon vorbei war (zufällig: Außenteam fällt drüben gegen die wartenden Ormok-Enterer, danach die Crew an Bord) | Test ging davon aus, dass der Gegner noch da ist | Schritt wird übersprungen, wenn kein Gegner mehr da ist (nur der Test, kein Spielfehler) | `smoke_boarding.gd` dreimal ohne Fehler |
| Englisch: „Fold Core“ mal groß als Name, mal klein („fold core“) | Texte aus Prolog und Bossen von verschiedenen Agenten | Überall „Fold Core“ (Eigenname wie im Deutschen „Faltkern“) | `tools/i18n_check.py` |

### Geprüft, kein Fehler

- Kaperung eines Bosses: Alle Bosse (auch Rotzahn ohne Enterkommando) haben `self_destruct`; tote Crew führt zur Selbstzerstörung und danach zu „sieg“ samt Boss-Beute, Sektorende bzw. Finale. Außenteam drüben stirbt dabei, wenn es nicht vorher zurückbeamt (gewollt, Warnung bei 25 % Hülle)
- Hornisse nach der Kaperung: Während der 10 s Selbstzerstörung startet keine neue Drohne vor Ablauf von `first` (12 s); bereits fliegende Drohnen schießen weiter (siehe Unklar)
- Faltkern: Systemtausch nimmt Raum-IDs mit (`shuffle_systems`), Teleporter- und Hangar-Abfragen gehen über die ID bzw. das System und bleiben richtig; eigenes Außenteam drüben sabotiert danach die neuen Systemräume
- Finale: Dialog „Haven Prime“ übersteht Speichern/Laden (2 Optionen, kein Kampf wartet), die Wahl setzt `result = geschafft` und `ending`; danach wird der Spielstand gelöscht
- *(überholt)* Endlos: Ausgang ist ein Boss reihum, ohne Finale; alte Endlos-Spielstände behalten ihren Ausgang „ausgang“ (Migration in `save_game.gd`)
- Planeten: Landen, Notsignal und Sprung sind während eines Außeneinsatzes gesperrt (`away` in `can_jump_to`, `can_send_distress`, `can_leave_sector`); Außeneinsatz wird gespeichert und beginnt nach dem Laden neu; stirbt das ganze Team und damit die ganze Crew, endet der Run; stirbt nur die Captain, geht der Run weiter (es gibt keine Sonderregel für die Captain)
- Planeten und Jägerfront: Landen kostet in der Jagd einen Frontschritt, überholte Aufträge verfallen; ist das System danach überrannt, greifen die Jäger nach dem Ende der Kette an
- Module: Batterie, Teleporter und Droiden-Bay passen zusammen genau in die drei Erweiterungsräume des Frachters; ist keiner frei, bietet der Händler kein Modul an (`module_problem`); Startschiffe belegen keine Erweiterungsräume
- Prolog: `Game.tutorial` verhindert Speichern, Bestwert und Run-Protokoll; Sektor-Story-Fragmente werden im Prolog nicht freigeschaltet (nur die Fundstücke auf Keth-4, gewollt)
- Run-Protokoll: Bosskämpfe als Art „boss“, Kaperung mit Ausgang „gekapert“, Landungen (`landed`) und Außeneinsätze (`away`) werden erfasst

### Unklar, Entscheidung nötig

- **Teleporter auf getarnten Schleier:** *Entschieden (Koordinator):* „Nicht anvisierbar“ gilt auch fürs Beamen. `Battle.target_cloaked()`, Hinweis „Teleporter: Ziel getarnt“. Test `test_no_beaming_onto_cloaked_boss`.
- **Gegner schießt während der Selbstzerstörung weiter:** *Entschieden (Koordinator):* Ohne lebende Crew feuert der Gegner nicht mehr und der Boss-Kniff (Drohnen, Phasen, Falten) ruht; schon fliegende Schüsse schlagen noch ein. Test `test_crewless_enemy_holds_fire_during_self_destruct`.
- **Flucht während der Selbstzerstörung:** Wer in den 10 s wegspringt, verliert die Boss-Beute; der Boss wartet beim Rücksprung wieder mit voller Crew. *Belassen:* Flucht ist eine bewusste Entscheidung, ein Sonderfall lohnt nicht.
- **Story-Liste im Lexikon:** Mit 19 Fragmenten wird die Liste eng (9 Pixel je Eintrag auf 16:9, auf 4:3 mit eigener Reiterzeile noch enger). Bei weiteren Fragmenten wäre Blättern oder Gruppieren nach Kapiteln nötig. *Erledigt:* Die Liste blättert jetzt seitenweise (siehe unten).
- **Lexikon auf 4:3 nicht angesehen:** Die neue Reiterzeile ist per Test abgesichert, ein Bildschirmfoto unter xvfb ließ sich in dieser Umgebung nicht erzeugen.

## Endlos-Modus ohne Bosse, mit Elite-Gegnern (Wunsch Spielleiter, 1.12.2026 morgens)

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Bosse im Endlos-Modus | entfernt; Ausgang wieder „ausgang“ (Sektor geschafft beim Ankommen) | Vorgabe | `RunState._setup_sector` (Kartenaufbau) |
| Elite-Gegner | nur Endlos, je Sektor 2 Kampfknoten ab Spalte 2, alle 3 Sektoren +1, höchstens 4; fest aus Seed, nicht gespeichert | „zwischendurch stärkere Gegner“: spürbar, aber nicht jeder Kampf | `data/enemies.json` → `elite` (`modes` um `"jagd"` erweitern, um sie auch in der Jagd zu haben) |
| Stärke | Gegnerstufe +4 (bessere Schiffe/Waffen aus den Stufen), Hülle +6 und +1 je Sektor, +1 Schildschicht | etwa wie zwei Sektoren weiter, ohne eigenen Kniff | `elite.depth_bonus`, `hull_bonus`, `hull_per_sector`, `shield_bonus` |
| Beute | Rohstoffe ×1,6 (Stufe +4 mitgerechnet), +1 Treibstoff | Risiko soll sich lohnen; Treibstoff hält den Endlos-Modus am Laufen | `elite.loot_factor`, `fuel_bonus` |
| Anzeige | Karte: roter Ring mit drei Zacken; Infofeld „Elite-Gegner: stärker, mehr Beute“; Kampfbeginn mit Alarm und Hinweis | Spieler soll ausweichen oder gezielt angreifen können | `map_view.gd` (`_draw_elite_marker`), `ship_screen.gd` (`_start_battle`) |
| Nebenbei | Infofeld am Jagd-Ausgang zeigt jetzt den Bossnamen statt „Flaggschiff der Piraten“ | Text war seit den eigenen Bossen falsch | `map_view.gd` |

Test: `test_endless_has_elite_enemies_instead_of_bosses`; `test_endless_mode_has_exit_and_no_front` wieder wie vor den Bossen.

## Eigene Grafiken für Bosse, Drohnen und Planetenobjekte (1.12.2026)

Ersetzt die Platzhalter aus „Bosse je Sektor“ (Zeilen *Bossschiffe* und *Drohnengrafik*) und aus dem Prolog (*eigene Sprites für Kapsel, Gas*). Alles entsteht mit `python3 tools/artgen/build.py bosse`.

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Bossschiffe | Eigene Sprites für Rotzahn, Schleier, Hornisse, Flaggschiff und den Schweren Kutter statt eingefärbter Standardschiffe (`tint` entfällt). Raumaufteilung und Türen liest `ship_bosses.py` direkt aus dem Schiffs-JSON; der Build schreibt Sprite-Pfad, Rasterursprung, Mündung, Triebwerke und Schildblase zurück ins JSON | Sprite und Spiellogik können so nicht auseinanderlaufen | `tools/artgen/ship_bosses.py` (`BOSSES`, je Schiff eine `hull_*`-Funktion) |
| Geteilte Räume | Hangar (Hornisse) sowie Reaktor und Teleporter (Schleier, Schwerer Kutter) haben jetzt echte Wände im Sprite, `"wall": true` entfällt dort. Außen am Rumpf sitzt unter dem Teleporterraum eine Teleporter-Antenne | Die nachgezeichnete Wand fehlte im Sprite; die Antenne zeigt, wer entern kann, ohne die Raumbelegung zu verraten | `teleporter_emitter` in `ship_bosses.py` |
| Platz im Kampfbild | Gegner bleibt mittig zum eigenen Schiff, wird aber so verschoben, dass Name und Hüllenbalken unter der Kopfzeile und das Sprite über der Infozeile bleiben | Die Bosse sind bis 108 px hoch, der Name rutschte sonst unter die Kopfzeile | `_layout` in `ship_screen.gd` |
| Jäger-Drohne | Eigene Figur (20 × 14): startet aus dem Hangar, schwebt am Rand der Schildblase vor dem Bug, blitzt bei jedem Schuss (die Schüsse kommen jetzt von ihr) und fliegt ab, wenn sie leer ist; steht in der Pause still | Der Hangar-Kniff ist sichtbar, ohne die Logik anzufassen (nur Darstellung von `BossMechanic.drones`) | `scripts/view/drone_swarm.gd`, Sprite in `objects.py` (`drone_svg`) |
| Planetenobjekte | Kachelatlas `assets/ui/planet_tiles.png`: Bergungskiste (bleibt nach dem Aufheben offen liegen), drei Kristalladern, Wrackwand und Kapselwand als Autotiles (je 16 Nachbarmasken), Giftgas in vier Frames über 2 × 2 Kacheln. Kapselwand = Wand am Rand von `air_rect` | Boden, Fels, Luke, Leck und Medkit bleiben prozedural, weil sie dort gut funktionieren | `tools/artgen/objects.py`, `planet_view.gd` |

## Entern, Module, Sensoren, Planeten, Bosse (Wunsch Spielleiter, 1.12.2026)

Umgesetzt nach der Liste „nächste Schritte“: Reparaturbots, Einzelauswahl beim Beamen, Befehle an das Außenteam, Teleporter im Schiffsausbau, Sensoren mit mehr Sicht, Planeten-Scan, drei neue Planetenketten und fünf Bausteine, Beute je Boss, Hangar als reparierbares System, Story-Fragment für das Flaggschiff.

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Reparaturbots | Kein eigener Bottyp: Jeder Bot der Droiden-Bay kämpft, wenn Enterer an Bord sind, und repariert sonst. Bots sind jetzt auch außerhalb des Kampfs unterwegs | GDD wollte frei wählbare Belegung; eine Auswahl wäre auf dem Handy fummelig, und ohne Enterer hätten Abwehrbots nichts zu tun | `ShipState._update_bots`, `_bot_task_room` |
| Tempo und Ziel | Bot arbeitet mit 0,5 (Crew ohne Erfahrung 1,0). Je Bot ein Raum; Räume ohne Crew zuerst, dann der kürzeste Weg. Reihenfolge im Raum wie bei der Crew: Feuer, Leck, System | GDD „langsamer als Crew“; zwei Bots im selben Raum wären verschenkt | `ShipState.BOT_REPAIR`, `_crew_work` (`_work_factor`) |
| Teleporter: Energie und Balken | Balken = Personen (2/3/4), Energie = Ladezeit (22/15/9 s). Vorher bestimmte die Energie beides | Vorgabe „je mehr Energie, desto weniger Cooldown“; Ausbau und Energie haben so getrennte Wirkung | `Boarding.CAPACITY`, `CHARGE_TIME`, `capacity()`, `charge_time()` |
| Teleporter kaufen | Zusätzlich im Schiffsausbau (Zeile unter den Systemen, KAUF) für 70 statt 50 beim Händler, ebenfalls erst ab Sektor 2 und mit Reaktor 10 | Vorgabe „zum Kauf und Ausbau“; GDD „erst Mitte bis Ende des Runs“ bleibt; Händler bleiben günstiger | `refit_price` in `data/upgrades.json`, `RunState.refit_module*`, `ShipPanel._draw_systems` |
| Einzelauswahl beim Beamen | TELEPORTER wählt alle im Teleporterraum vor (bis zur Kapazität, blauer Rahmen); Antippen einer Person dort (Schiff oder Crew-Liste) nimmt sie heraus oder wieder dazu; Knopf zeigt „1/2 · Ziel?“ | GDD „dann Crew im Teleporterraum wählen“; Vorauswahl spart Tippen im Normalfall | `ship_screen._on_beam_pick`, `ShipView.pick_mode`, `marked`, `Boarding.beam_party` |
| Befehle an das Außenteam | Eigene Person drüben antippen (Auto-Pause), dann einen Gegnerraum: Sie geht hin und bleibt, kämpft und sabotiert dort, auch wenn das System schon zerstört ist. Ohne Befehl wie bisher selbstständig | Gezielt den Teleporter, Hangar oder die Reparierer angehen; „bleibt“, damit ein Befehl nicht sofort von der KI überschrieben wird | `ShipState.hold_intruder`, `_intruder_ai`, `Battle.order_away`, `ShipView.own_away` |
| Sensoren auf der Karte | Notrufe Stufe + 1 Sprünge weit (Startschiff unverändert 2), ab Stufe 2 Systemtypen in Stufe − 1 Sprüngen (Dreieck = Schiff, „?“ = Ereignis, Ring = leer) | Vorgabe „je mehr Energie, desto mehr sieht man“; das Startschiff mit 1 Balken verliert nichts | `Sensors.distress_range`, `scan_range`, `RunState.scanned_type`, `MapView._draw_scan_marker` |
| Planeten-Scan | Im Infofeld des Planeten: Stufe 1 Klima, 2 Lebenszeichen und Gefahr, 3 Fund. Texte je Kette unter `scan` | GDD „Planet scannen“; Texte von Hand, damit sie zur Kette passen | `scan` in `data/planet_events.json`, `Sensors.planet_lines`, `RunState.planet_scan` |
| Neue Planetenketten | Die Kuppel im Eis (Veyari, Androide; Sensorphalanx = +1 Sensorbalken oder Story), Verstummter Funkmast (Androide, Petrani; Gildenbrief oder Rohstoffe mit schlechtem Ruf), Absturzstelle in der Schlucht (Kith’ra, Ormok; Flugschreiber von Späher Drei oder Pulslaser) | Eiswelt mit Forschungsstation stand im GDD-Entwurf; jede neue Kette hat eine eigene Belohnungsart | `data/planet_events.json` |
| Neue Effekte | `upgrade` (ein Balken für ein System, voll = 15 Rohstoffe), `perk` (Perk an Bord, doppelt = halber Preis) | Für Sensorphalanx und Bossbeute; geprüft in `EventBook.validate` | `RunState._apply`, `_upgrade_effect` |
| Neue Bausteine | Mittelstücke Schlucht, Kuppel (Medkit und Kiste hinter einer Luke), Sumpf (Gas, Kisten); Zielstücke Forschungskuppel (Fund hinter Luke), Funkmast (Fund mitten im Gas). Jede Kombination aus Start, Mittel- und Zielstück ist begehbar (Test) | Mehr Abwechslung; Lecks (`X`) nur, wo es Luft gibt, also nicht in Zufallskarten | `data/planets/blocks.json` |
| Beute je Boss | Rotzahn Brandkanone, Schleier Ausweichdüsen (Perk), Hornisse Droiden-Bay, Flaggschiff volle Hülle vor dem Finale; dazu eigene Spannen für Rohstoffe und Treibstoff | Jede Beute passt zum Kniff des Bosses; Werte vorläufig, Balancing nach Testspielen | `reward`, `bonus` in `boss.list` (`data/enemies.json`), `RunState.boss_loot` |
| Hangar | System `hangar` mit 3 Balken im Hangarraum, passiv (keine Energie). Jeder Spielertreffer im Hangar kostet so viele Balken wie Schaden (wie vorher „3 Treffer“), die Gegner-Crew repariert ihn wie jedes System. Nach der Reparatur startet die erste Drohne frühestens nach `first` (12 s) | Vorschlag aus dem Bossteil; macht Reparierer und das Außenteam (Sabotage, Befehl in den Hangar) zur Gegenstrategie | `BossMechanic._install_hangar`, `_check_hangar`, Ereignis `hangar_up` |
| Story | Boss- und End-Fragmente waren schon freigeschaltet (Notiz im Prolog-Abschnitt war veraltet). Neu: Fragment für das Flaggschiff und zwei Planetenfragmente (geräumte Station, Flugschreiber von Späher Drei) | Das Flaggschiff war der einzige Boss ohne Fragment; die Planeten erzählen die Werftkommission weiter | `data/story.json`, `story` im Bosseintrag |
| Lexikon blättert | Mit 22 Fragmenten wären die Zeilen nur noch 8 px hoch. Unter 13 px blättert die Liste seitenweise (Pfeile unter der Liste, Mausrad) | Zeilen bleiben auf dem Handy treffbar (siehe „Story-Liste im Lexikon“ unter Integrations-Prüfung) | `HudStyle.codex_page_size`, `CodexView.scroll_page` |
| Spielstand | Kein neues Format: Bots, Haltebefehle und Hangar leben nur im Kampf bzw. entstehen neu | Formatversion bleibt unverändert | – |

Prüfen: neue Tests in `game/tests/run_tests.gd` (Teleporter-Energie, Einzelauswahl, Befehle, Reparaturbots, Sensoren, Planeten-Scan, Bausteine, `upgrade`, Bossbeute, Hangar-Reparatur, Lexikon-Blättern) und die vier Rauchtests. Bildschirmfotos unter xvfb angesehen: Karte mit Sensoren und Planeten-Scan, Schiffsausbau mit KAUF, Teleporter-Auswahl 1/2, Befehl an das Außenteam, Lexikon Seite 1 und 2.

**Offen:** Bot-Grafik ist weiter die des Androiden; Planeten-Scan zeigt keine Spezies-Optionen vorab; Balancing der Bossbeute und des Teleporterpreises im Schiffsausbau nach Testspielen.

## Prolog-Hänger, Gegner-Flucht, Crew-Liste (Wunsch Spielleiter, 1.12.2026 nachmittags)

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Ursache des Prolog-Hängers | Trifft der Späher den Antrieb (oder das Cockpit) bis zur Zerstörung, repariert ihn niemand von selbst: Jonas und Ilka sitzen an Waffen und Schilden, im Antriebsraum steht keiner. Der Antrieb lädt nie, der Schritt „Weg hier“ sagte dazu nichts. Mit Mara an der Konsole trat das nur zufällig häufiger auf (nachgestellt mit absichtlich zerstörtem Antrieb) | – | – |
| Lösung | Im Schritt „Weg hier“ zeigt der blinkende Rahmen bei zerstörtem Antrieb oder Cockpit auf den Raum, dazu der Hinweis „Antrieb zerstört: jemanden zum Reparieren in den Antriebsraum schicken“. Derselbe Hinweis gilt im ganzen Spiel beim Tippen auf SPRUNG und auf der Karte (vorher „Der Antrieb braucht Energie“, was bei zerstörtem Antrieb irreführte). Der automatische Durchlauf schickt dann Jonas hin | Spieler sollen nie ohne Erklärung festsitzen | `_broken_jump_system`, `_broken_jump_hint` in `ship_screen.gd`; `tests/drive_prolog.gd` |
| Mara an der Konsole | Sitzt beim Start an Bord gleich an der Cockpit-Konsole, der Antrieb lädt sofort, kein „Pilot?“ mehr | Der frühere Grund dagegen (Hänger) war ein anderer | `Prolog._seat_pilot`, Test `test_prolog_ship_run` |
| Gegner-Flucht | Sektor 1: 15 %, ab Sektor 2: 35 % wie bisher (Obergrenze). Jäger, Bosse und der Prolog-Späher fliehen nie (der Späher floh vorher, weil er kein „Jäger hinter der Front“ war) | Am Anfang soll die Mechanik seltener vorkommen | `flee` in `data/enemies.json`, `flee_factor` je Schwierigkeit, `RunState.enemy_flee_chance`, Test `test_enemy_flee_chance` |
| Schwierigkeitsgrade | Übersicht aller Stellschrauben je Stufe, abgeleitete Werte und Einschätzung zu Wahnsinn | Werte anpassen ohne Code zu lesen | `docs/schwierigkeitsgrade.md` |
| Crew-Liste | Ganze Figur statt Kopfausschnitt (die Sprites sind Draufsichten, der Ausschnitt schnitt Schultern und Arme ab). Halbe Größe, Kith’ra kleiner, Liste 4 px breiter | Meldung „Spielerfiguren werden abgeschnitten“ | `CrewArt.draw_figure`, `crew_panel.gd`, `shop_panel.gd` |
| Run-Protokoll auswerten | `tools/runlog_report.py`: Siegquote je Modus und Schwierigkeit, Ursachen, Verlauf je Sektor, teuerste Gegner und Ereignisse, Crew-Verluste, Treibstoff-Engpässe; `--csv`, `--json` | Testspiele sollen sofort Zahlen liefern | `tools/runlog_report.py` |
| Geführter Prolog (Wunsch Spielleiter) | Nur antippbar, was der Kasten nennt; alles andere abgedunkelt (65 %), Fehltipp: Kasten blitzt hell, wackelt, Ton „ui_deny“. Freie Flächen je Schritt: Laufbefehle auf dem Planeten = Crew-Namen, Figuren und Ziel mit Nachbarkacheln („Zur Kapsel“: ganze Karte, damit man um das Gas herumführen kann); „Durchhalten“ = alles für den Kampf außer SPRUNG, KARTE, SCHIFF; „Weg hier“ = SPRUNG, bei zerstörtem Antrieb oder leerem Cockpit zusätzlich Crew und Schiff; „Sternenkarte“ = Karte, SPRUNG und KARTE (Ausweg nach ZURÜCK). Menü ≡ und Escape gehen immer (Prolog beenden) | Spieler sollen den Anweisungen genau folgen können und nichts anderes auslösen | `TutorialCoach.strict/allowed/always`, `_step_allowed`, `_tutorial_allowed`; Test `tests/smoke_prolog_gate.gd` |

**Offen:** `face` in `data/species.json` wird nicht mehr genutzt.

## Sensoren, sichtbare Boni, Luft, Bewegungsposen (Wunsch Spielleiter, 1.12.2026 abends)

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Gegnerschiff ohne Sensoren | Unter Sensorstufe 2 (Besatzung) sieht und hört man nicht mehr, was drinnen passiert: kein Reparaturbalken, Feuer brennt gleichmäßig (man sieht nicht, ob gelöscht wird), keine Funken und Töne bei Reparatur, Löschen, Flicken, kein „… gefallen“ samt Ton. Ausnahme: Räume, in denen eigene Leute drüben stehen. Rote Schadensanzeige bleibt (eigene Treffer kennt man) | Meldung: Reparatur, Fortschritt, Löschen und Tote waren trotz fehlender Sensoren erkennbar | `ShipView.sees_inside`, `ShipScreen._hidden_inside` |
| Boni der Crew sichtbar | Restzeiten statt nur Balken: Waffenkarten zeigen Sekunden bis zum Schuss, Schilde neben den Kreisen oben links („1.7s +15%“), Reparatur über dem Balken im Raum. Grün = schneller als ohne Besatzung bzw. als ein Mensch ohne Erfahrung. Dazu wird der Waffen-Ladebalken mit Besatzung kürzer (gesparter Rest grün gestrichelt): geht jemand weg, wird er sofort länger und die Zeit springt hoch. Werte der Boni unverändert | „Man erkennt den Vorteil nicht“; der Vorschlag Balken verlängern und Sekunden, beides umgesetzt | `WeaponPanel._draw`, `StatusBar._shield_label`, `ShipView._draw_overlay`, `ShipState.weapon_speed/shield_seconds_left/repair_seconds_left`, Test `test_skill_shows_in_timers` |
| Luft ohne Lebenserhaltung | Jeder Raum verbraucht 1 %/s (`O2_DRAIN`), auch mit Lebenserhaltung. Fällt sie aus, ist die Luft nach 90 s unter 10 % (Ersticken) | Vorschlag „1 O2 pro Sekunde“, langsam knapp statt gar nicht | `ShipState.O2_DRAIN`, Test `test_oxygen_runs_low_without_life_support` |
| Nachfüllen | Nach Stufe 5/10/16 %/s statt 4 %/s je Balken; netto füllt Stufe 1 ein leeres Schiff in 25 s, Stufe 2 in 11 s, Stufe 3 in 7 s | Ausbau soll spürbar sein | `ShipState.O2_REFILL_BY_LEVEL` |
| Vakuum | Offene Schleuse 18 %/s statt 60 %/s, Leck bleibt 15 %/s (Planeten nutzen denselben Wert). Stufe 3 hält ein Leck gerade so und verliert an offener Schleuse nur 3 %/s. Ohne Lebenserhaltung ist ein Raum in gut 5 s leer, Feuer und Enterer ersticken also weiter, wenn man die Lebenserhaltung herunterfährt | Wunsch: volle Lebenserhaltung hält fast gegen Vakuum. Folge: Schleuse ist kein Sofort-Löschen mehr bei hoher Lebenserhaltung | `ShipState.O2_VENT`, Test `test_full_life_support_nearly_holds_vacuum`; angepasst: Schleusen-, Tür-, Feuer- und Kaperungstests (längere Zeiten bzw. Gegner ohne Luftaufbereitung) |
| Gegner-Luft | Luftaufbereitung (`oxygen_regen` 4 %/s) bleibt; mit dem Verbrauch netto 3 %/s | Kein eigener Wert nötig | `data/ships/*.json` |
| Bewegungsposen | Sprite-Sheets der Bord-Figuren mit 7 Zeilen (Stehen, Gehen ×2, Arbeiten ×2, Kämpfen ×2) je 4 Richtungen, aus der Materialkarte erzeugt: Hände und Füße werden je Pose verschoben (Hände liegen vorn, Füße nur in freie Felder). Gehen wechselt je halbe Kachel und wippt 1 px; Arbeiten (Reparieren, Flicken, Löschen, Aufbrechen, Sabotieren) und Kämpfen im Takt. Zeile 0 ist die alte Figur, unverändert | Wunsch: richtige Geh-, Kampf- und Reparaturanimation, Hände sichtbar genutzt | `tools/artgen/crew_poses.py` (`LIMBS`, `SHIFTS`), `build.py crew`, `CrewArt.setup_sprite/frame_of`, Test `test_crew_sheets_have_poses` |

Prüfen: `run_tests.gd` (211 Tests) und die Rauchtests ohne Skriptfehler; Bildschirmfotos unter xvfb angesehen (Waffenkarten mit Restzeit, Schildzeit oben links, Reparaturzeit im Raum, Gehpose, Luftpfeil).

**Offen:** Die Basis-Sheets `<spezies>_klein_sheet.png` (Lexikon, Startauswahl) haben weiter nur die Standfigur; die Posen sind am kleinen Maßstab bewusst schlicht (1–3 px Versatz).

## Crew-Liste, Planetenräume, gelandetes Schiff (Wunsch Spielleiter, 1.12.2026 abends)

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Crew-Liste | Zeigt die Bord-Figur (Sheet, Blick nach unten) in Originalgröße statt des halb verkleinerten Porträts | Die Liste war feiner aufgelöst als die Figuren an Bord; jetzt gleich pixelig. Händler und Lexikon behalten das große Porträt | `CrewArt.draw_board_figure`, `crew_panel.gd` |
| Leere Räume auf Planeten | Ursache: Die Fundstelle (`Z`, Ziel „fund“) wurde gar nicht gezeichnet; man fand etwas in einem scheinbar leeren Raum. Jetzt Bergungskiste mit goldenem Rahmen und Peilsignal, nach dem Bergen offen. Der Wrack-Baustein (Raum hinter Luke, bisher wirklich leer) hat ein Fundstück | Was man findet, soll man vorher sehen; ein Raum hinter einer Luke soll sich lohnen | `PlanetView._draw_fund`, `fund_taken` (gesetzt in `AwayMission._step`), `data/planets/blocks.json` |
| Gelandetes Schiff | Erst eine Frachter-Außenansicht mit Deckplatten über den Räumen; Rückmeldung: man sah noch die Raumform. Jetzt landet das **Landungsshuttle** (das Beiboot aus der Shuttlebucht, 44 × 26 px, Originalgröße, so pixelig wie die Figuren); der Frachter bleibt im Orbit | Ein kleines Landungsschiff passt zum Maßstab der Planetenkarte und braucht keine Räume | `tools/artgen/shuttle.py`, `assets/ships/shuttle.png`, `PlanetView.SHIP_TEXTURE` |
| Fremde Schiffe in Ereignissen | Ereignisse mit `ship` (12 Stück: Gildenfrachter, Piratenzoll, Schmuggler, Geleitschutz, Notsignal-Händler/-Piraten/-Patrouille, Rasks Versteck, Konvoi, Lazarettschiff, Frachtkontakt) zeigen das Schiff im Bildfeld des Dialogs als **Außenhülle ohne Räume**, verkleinert in Zweierpotenzen; `ship_tint` färbt fremde Frachter anders als den eigenen. Ein Bild rechts neben dem eigenen Schiff wurde verworfen: Der Dialog deckt die Fläche fast ganz ab, und große Schiffe passten nicht neben das eigene | Wunsch: fremde Schiffe mit Auftrag nur von außen | `EventDialog._draw_ship`, `ship`/`ship_tint` in `data/events.json` und im Dialog (`RunState._open_event`, Ergebnis-Dialog), Test `test_event_ships_show_exterior` |
| Außenhüllen | Für jedes Schiff `<sprite>_aussen.png`: Raumfläche + 3 px (ohne Außenkontur) mit dem Mittel der grauen Rumpfpixel rundherum gefüllt (farbige Streifen zählen nicht), Licht-Verlauf oben links → unten rechts, Plattenfugen im Versatz auf eigenem Raster (14 × 26 px), Nieten, dann Palette | Die Raumform darf nicht durchscheinen | `tools/artgen/exteriors.py` |

## Treibendes Gas, einheitliche Crew, Außenhüllen mit Aufbauten, neue Spielerschiffe (Wunsch Spielleiter, 1.12.2026 nachts)

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Giftgas | Beides umgesetzt: Gaswolken treiben im leichten Wind 2 Kacheln hin und her (12 s, Windrichtung fest je Planet aus der Kennung, auf breiten Karten waagrecht), Felsen und Luken halten sie auf; Gasquellen `Q` füllen ihr Feld alle 1,2 s um eine Kachel, die nächste zur Quelle, und treiben nicht. Gezeichnet stufenlos verschoben, das Muster wandert mit. Die Gasspalte hat eine Quelle | Wunsch: „wie Nebel im leichten Wind“ bzw. „Quelle, die sich langsam füllt“; Timing wird zum Spielelement | `PlanetState` (`clouds`, `cloud_offset`, `gas_tile`, `_update_gas`), `PlanetView._draw_gas/_draw_vent`, `data/planets/blocks.json`, Test `test_gas_drifts_and_vents_fill` |
| Crew einheitlich | Händler (2-fach) und Startauswahl (1-fach, vorher auf 14 px gestaucht) zeigen die Bord-Figur; Lexikon war schon die Bord-Figur (3-fach). Keine großen Porträts mehr im Spiel | „Stelle das doch einheitlich um“ | `CrewArt.draw_sheet_figure`, `shop_panel.gd`, `loadout_view.gd` |
| Außenhüllen | Ziegelfugen raus. Flache Rumpffarbe (ein Verlauf zerfällt in der Palette in harte Diagonalen), wenige große Platten, je Raum ein Aufbau passend zum System darunter: Geschützturm (Waffen, Rohr zum Bug), Sensorschüssel, Schildemitter, Lüftungsgitter (Reaktor, Lebenserhaltung, Antrieb), Fensterreihe (Cockpit), Luken (Medbay, Module), Antennen (sonst). Nur wenn der Aufbau ganz auf den Rumpf passt und nicht zu nah an einem anderen sitzt | „Sieht aus wie eine Ziegelmauer“ | `tools/artgen/exteriors.py` (`PARTS`, `details`, `panels`) |
| Neue Spielerschiffe | Zwei eigene Rümpfe mit eigenem Grundriss: Späherkorvette (Pfeil 7 × 4, 1 Punkt) und Bergungsschlepper (Kasten 6 × 5, 2 Punkte), beide von Anfang an wählbar. Gebaut mit dem Gegner-Generator, gespiegelt (Bug rechts), Frachterfarben und Raumsymbole, Erweiterungsräume mit Gitter und „+“. Schiffs-JSON wird mitgeschrieben (`hull_x` neu) | Andere Formen und Räume für den Spieler | `tools/artgen/ship_player.py`, `data/ships/korvette.json`, `schlepper.json`, `ships` in `data/loadout.json`, Test `test_player_ships_have_own_layouts` |
| Frachter-Annahmen im Code | Startplätze der Crew aus den Konsolen (Frachter unverändert), Rumpfbreite für die Bildschirmaufteilung aus `hull_x`, Symbole der Energieleiste aus der Raummitte statt fest +8 px (bei 1 × 2-Räumen war es ein falscher Ausschnitt), eigene Schiffe im Lexikon bekannt und vorn | Sonst passten Crew, Layout und Energieleiste nur zum Frachter | `RunState._start_tile`, `ShipScreen._player_hull_x`, `PowerPanel.setup`, `Codex.STARTERS` |

Prüfen: `run_tests.gd` (214 Tests), alle Rauchtests und der Prolog-Durchlauf ohne Skriptfehler; Speichern/Laden mit der Korvette geprüft; Bildschirmfotos angesehen (Kampf mit Korvette und Schlepper, Energieleiste, Startauswahl, treibendes Gas mit Quelle, Außenhüllen).

**Offen:** Die neuen Schiffe sind nicht gegen Testspiele abgestimmt; Bergungsfrachter, Kurier- und Kanonenfrachter sind weiter Frachter-Varianten.

## Mehr Hindernisse und Labyrinthe auf Planeten (Wunsch Spielleiter, 1.12.2026 nachts)

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Neue Mittelstücke | Brandgang (kurz durchs Feuer oder lang außen herum; Fundstück nur durchs Feuer), Engpass (Gasquelle füllt den direkten Weg, Umweg oben/unten), Wrackhalle (16 breit, vier Räume hinter Luken: Fundstück, Medkit, Gasraum mit Fundstück, Brand mit Fundstück; treibende Wolken in der Halle) | Jede Stelle soll eine Abwägung sein: Zeit gegen Lebenspunkte gegen Beute. Jeder Baustein hat einen sicheren Umweg (geprüft) | `data/planets/blocks.json` |
| Labyrinth | Je Karte neu erzeugt (Tiefensuche über 7 × 5 Zellen, 16 × 12), 4 Querwege (einer als Luke), 2 Fundstücke in Sackgassen, vor einem eine Gaswolke. Gibt es keine Sackgasse mehr, liegt das Fundstück an einer festen Zelle | Irrwege und Abkürzungen fordern Planung, ohne je unlösbar zu sein | `PlanetState.maze_rows`, `block_rows`, `"procedural": "labyrinth"`; Test `test_labyrinth_blocks_are_solvable` (100 Seeds) |
| Kartengröße | Mittelstücke dürfen breiter als 8 sein; die Anzahl je Kette (`walk.middle`) bleibt | Breitere Stücke bringen mehr Inhalt, ohne jede Kette länger zu machen | `PlanetState.generate`, Test `test_planet_generated_maps_are_valid` |

| Häufigkeit (Rückfrage) | Brandgang, Engpass, Wrackhalle und Labyrinth mit Gewicht 3, die übrigen 1: rund 55 % aller Mittelstücke sind fordernd | Wunsch: neue Stücke häufiger | `weight` in `data/planets/blocks.json`, `PlanetState.pick_block`; Test `test_planet_blocks_weighted_and_one_more` |
| Länge (Rückfrage) | Jede Karte ein Mittelstück mehr als in der Kette (`walk.middle` + 1, also 2–4) | Wunsch: ein Stück mehr je Planet | `RunState.EXTRA_PLANET_BLOCKS` |

## Luftmangel: Rückzug, Warnung, langsameres Ersticken (Wunsch Spielleiter, 1.12.2026 nachts)

Anlass: Run-Protokoll (Jagd, normal, Frachter): Ein Schwerer Kutter tötete in Sektor 2 drei von vier Leuten, zwei davon durch Sauerstoff. Ohne Crew war der Boss Schleier danach nicht zu schaffen. Ursachen im Code: Crew blieb in Räumen ohne Luft stehen, Ersticken dauerte nur 17 s, „O2“ oben links zeigte den Schnitt über alle 12 Räume (ein leerer Raum ≈ 92 %), Luftmangel war rosa und damit kaum von rotem Schaden zu unterscheiden.

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Rückzug | Wer steht, nicht kämpft und unter 15 % Luft ist, geht in den nächsten Raum mit mindestens 30 % ohne Feuer; zurück an den alten Platz ab 50 %. Kein Ausweichraum: bleibt stehen, neue Suche nach 1 s | Leute sollen nicht unbemerkt ersticken; 15 % statt 10 %, damit sie meist ohne Schaden hinauskommen | `ShipState.O2_RETREAT/O2_SAFE/O2_RETURN`, `_air_retreat`, `_air_refuge`; Tests `test_crew_leaves_airless_room_and_comes_back`, `test_order_into_good_air_keeps_retreat` |
| Befehl geht vor | Ein eigener Befehl in einen Raum unter 50 % Luft hält die Person dort, bis sie den Raum verlässt oder die Luft 50 % erreicht. Befehl in gute Luft schaltet den Rückzug nicht ab | Wunsch: überschreibbar, sonst wird ein Leck nie geflickt | `CrewMember.air_order_room`, `ShipState._note_order`; Test `test_order_into_airless_room_overrides_retreat` |
| Leck flicken | Ein Leck im eigenen Raum wird zu Ende geflickt, solange die Person über 50 % LP hat | Sonst flieht die Crew vor dem Leck, das sie gerade schließt | `ShipState.PATCH_UNTIL_HP`; Test `test_crew_patches_breach_in_bad_air` |
| Gegner | Gegner-Crew weicht nicht aus | Ihre KI schickt die Leute ständig an ihre Plätze zurück (Hin und Her); Schleuse gegen Enterer und Gegner bleibt wirksam | `ShipState.auto_retreat`, `RunState.create_enemy`; Test `test_enemy_crew_does_not_auto_retreat` |
| Ersticken | 3 LP/s statt 6: ein Mensch hält gut 33 s durch (vorher 17 s). Gilt auch auf Planeten | Zeit zum Reagieren | `ShipState.HP_SUFFOCATE`; Test `test_suffocation_takes_over_thirty_seconds` |
| Warnung | Ereignis `suffocating` je Person einmal, wenn sie zu ersticken beginnt und nicht gerade hinausgeht: Raum blinkt violett, Alarm, Hinweis, im Kampf Auto-Pause | Mitten im Enterkampf ging der Luftmangel unter | `ShipState._note_suffocating`, `ShipScreen._on_suffocating`; Test `test_suffocating_warns_once_without_refuge` |
| O2 oben links | Luft im schlechtesten Raum mit eigener Crew statt Schnitt (ohne Crew der Schnitt); unter 25 % violett, unter 10 % blinkend | Der Schnitt verbarg einzelne leere Räume | `ShipState.crew_air`, `StatusBar`; Test `test_crew_air_shows_worst_crewed_room` |
| Statusleiste (Rückfrage) | Schildschichten als kleine Wappen in Schildform statt blauer Kreise, ohne eigenes Schild-Symbol davor (sah aus wie eine Schicht mehr); die ladende füllt sich von unten. Unten Schilde, O2 und Ausweichen mit Trennstrichen, Ausweichen an fester Stelle. Breite genau aus dem Inhalt: 118 statt 129 px | Meldung: Der Schildkreis sah aus wie eine Luftblase neben „O2“; zu viel Platz verbraucht | `StatusBar` (`PIP`, `_shield_pip`, `_row1_width/_row2_width`) |
| Farben | Luftmangel violett (`HudStyle.COLOR_AIR`) mit Streifen „/“ (andersherum als die grauen Streifen leerer Erweiterungsräume), unter 10 % wandernd mit „O2“-Schild; Schaden bleibt rot, flächig mit Rahmen. Die Luftfläche lässt den roten Rahmen frei. Erstickende haben violette Lebensbalken. Legende mit Farbschlüssel | Wunsch: Luftmangel und Schaden waren beide rot | `ShipView._draw_oxygen/_hatch`, `CrewPanel`, `Legend.COLOR_KEY`, `PlanetView.LOW_AIR` |

Prüfen: `run_tests.gd` (229 Tests) und die Rauchtests ohne Skriptfehler; Bildschirmfotos unter xvfb angesehen (Farben alt und neu, Rückzug, Warnung, Legende).

## Gespräche, Begegnungen, Verhandlungen, Prolog ohne Lese-Schaden (Wunsch Spielleiter, 2.12.2026)

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Gespräche (Rückfrage „Ego-Perspektive oder Interview“) | Als Interview: unter dem Ereignistext je Zeile links der Sprecher, daneben die Zeile mit hängendem Einzug. Die Gegenseite steht in Orange, die eigenen Zeilen in Grün unter dem Vornamen des Captains (Ich-Perspektive). Auch Ausgänge können antworten | Zwei Parteien sind sofort unterscheidbar, und die Spielenden sprechen selbst. Ganz in Ich-Form zu erzählen hätte alle Ereignistexte umgeschrieben | `talk` in `data/events.json` (Sprecher `@du` = Captain), `RunState._talk`, `EventDialog._draw_body` |
| Umgestellte Ereignisse | Piratenzoll, Schmuggler, Havarierter Gildenfrachter, Geleitschutz und die drei Notsignal-Antworten sprechen jetzt als Gespräch | Dort reden schon vorher zwei Parteien | `data/events.json` |
| Begegnungen in leeren Systemen | 70 % der leeren Systeme haben ein fremdes Schiff (Pool `begegnung`, 8 Ereignisse): Gildenkonvoi, Flüchtlingsschiff, Kontrolle der Gilde, Fliegende Händlerin, Veyari-Pilger, Frachter in Not? (Falle mit Kampf möglich), Kith'ra-Kundschafter, Bergungsschlepper. Meist friedlich; Spezies- und Gildenbrief-Optionen wie bei Ereignissen | Wunsch: nicht immer in ein leeres Feld springen. Leere Systeme sind mit 13 % selten, darum eine hohe Chance | `encounters.empty_chance` in `data/run.json`, `RunState._place_encounters` |
| Ankunft im neuen Sektor | In 50 % der Sektorsprünge wartet am Startpunkt ein Schiff aus dem Pool `begegnung` (keines, das schon auf dieser Karte liegt) | Wunsch „bei Ankunft in einem Sektor“ | `encounters.sector_chance`, `RunState._sector_encounter` |
| Verhandeln statt sofort kämpfen | 35 % der Kampfknoten (ohne Elite) beginnen mit einem Funkspruch (Pool `verhandlung`, 5 Ereignisse: Wegezoll, Waffen im Anschlag, Falsche Flagge, Hungrige Piraten, Ein Flüstern im Funk). Das Bild zeigt den Gegner, der dort wartet (`ship: @gegner`). Effekt `peace` erspart den Kampf (Knoten gilt als geschafft, Protokoll `peace`), sonst greift genau dieser Gegner an, mit normaler Beute. Der Knopf zeigt dann „Kampf!“ | Wunsch: mal Kampf, mal diplomatischer Weg. Der normale Gegner bleibt, damit Stufe, Elite und Beute stimmen | `encounters.battle_chance`, Effekt `peace` in `RunState._apply`, `RunState._event_ship` |
| Kosten der Diplomatie | Frieden kostet meist etwas (Rohstoffe, Treibstoff) oder ist ein Glücksspiel (45–70 %). Spezies-Optionen (Ormok, Veyari, Androide) und der Gildenbrief bringen ihn sicherer und manchmal mit Beute | Verhandeln soll keine Gratis-Abkürzung um alle Kämpfe sein; Kampf bringt weiter die volle Beute | `data/events.json` |
| Schiffe der Begegnungen | Vorhandene Außenhüllen, eingefärbt (Frachter, Schlepper, Korvette, Kanonenboot). Kämpfe gibt es nur in Begegnungen mit Piraten (der Gegner kommt aus der normalen Stufe) | Ein Kampf gegen ein anderes Schiff als das gezeigte wäre verwirrend | `ship`, `ship_tint` je Ereignis |
| Prolog: kein Schaden beim Lesen | Auf Keth-4 wirken Gas, Feuer und Ersticken nur zu 15 %, und das Gas treibt nicht (keine Wolke, die unbemerkt auf die Figuren zieht, während ein Hinweis offen ist). An Bord hält der Jäger-Späher das Feuer, bis ein Ziel gewählt ist (oder der Schritt übersprungen wurde); seine Waffen laden so lange nicht | Wunsch: Man kann beim Lesen nichts tun, wird aber verletzt. Die Gefahr bleibt sichtbar und kostet beim Durchlaufen etwas, das Heilen am Medkit lohnt sich weiter | `PlanetState.PROLOG_HURT_SCALE`, `PlanetState.calm`, `Battle.enemy_hold`, `ship_screen.gd` (`_process`) |

Prüfen: `run_tests.gd` (238 Tests, neu: Begegnungen, Verhandlung mit Frieden und mit Kampf, Gespräch mit Captain, Sektorankunft, Prolog-Schaden, Späher hält das Feuer), Rauchtests ohne Skriptfehler, `tools/i18n_check.py` vollständig; Bildschirmfotos der Gesprächsdialoge unter xvfb angesehen.

**Offen:** Chancen und Kosten nach Testspielen abstimmen (Protokoll zählt `peace`); weitere Gespräche in Aufträgen und Planetenketten.

## Faltkern-Story und Zwischensequenzen (Wunsch Spielleiter, 2.12.2026 abends, selbständig über Nacht)

Auftrag: „Mehr Story um den Faltantrieb einbauen? Zwischensequenzen?“ Plan und Arbeitsstand: `docs/plan-story-faltkern.md`.

| Was | Entscheidung | Warum | Wo ändern |
| --- | --- | --- | --- |
| Story-Kern | Neu, ohne Bisheriges zurückzunehmen: Die Besatzungen der Jäger sind **Gefaltete**, Überlebende gefalteter Welten, an den Faltkern gebunden. Auf dem Kristall liegen Varens 212 Faltechos (das einzige Zeugnis ihrer Welten), die Namen der Kommission und Varens unfertige **Stillfaltung** (Faltsprung ohne Opfer). Die Werftkommission (Direktor **Hal-Imre**) braucht sie, um den Kern als „sauber“ zu verkaufen. **Iyen Thal** ist Varens Kollegin | Erklärt die offenen Stellen der bisherigen Story: warum die Flotte „weder Mensch noch Maschine“ klingt, warum „Ihr tragt, was uns gehört“, warum „unbeschädigt bergen“ | `data/story.json` (Kapitel „Der Faltkern“, 7 Fragmente + `ende_anklage`), GDD „Story-Bogen“ |
| Faltkern-Ereignisse | Pool `faltkern` mit 6 Ereignissen (`from_sector` 1–3). In jedem Sektor der Jagd liegt genau eines auf einem Ereignisknoten (eigener Zufall, Karte bleibt gleich), bevorzugt eines mit noch unbekanntem Fragment. Nicht im Endlosmodus. Gespräche im Interview-Format, Spezies-Optionen (Veyari, Androide) | Story soll in der Jagd sicher vorkommen, aber nicht jeden Run gleich. Die Bevorzugung sorgt dafür, dass man über mehrere Runs alles sieht | `RunState._place_faltkern`, `RunState.pick_faltkern`, `EventBook.story_reveals`, `data/events.json` |
| Neue Effekte | `story` darf eine Liste sein; `crew_add` mit `name` (Iyen Thal kommt als Veyari an Bord); `victory` darf `story` enthalten (Fragment erst nach gewonnenem Kampf) | Ein Ereignis enthüllt manchmal zwei Dinge; benannte Figuren sollen ihren Namen behalten | `RunState._apply`, `RunState.story_ids`, `EventBook.validate` |
| Drittes Ende „Die Namen der Welten“ | Option „Hal-Imre vor dem Rat stellen“ im Finale mit `requires.story` (Logbuch Varen 1, Die Gefalteten, Die Aufnahme). Fehlt etwas, ist sie ausgegraut mit „Beweise: x von 3“ statt versteckt | Belohnt das Sammeln über Runs. Sichtbar ausgegraut, damit man weiß, dass es mehr gibt und was fehlt (Hinweis im Lexikon) | Finale in `data/events.json`, `RunState._open_event`, `ship_screen._ending_text` |
| Aufnahme mit Risiko | Heimlich aufzeichnen gelingt zu 65 %, sonst Kampf gegen ein Schiff der Kommission (Beweis erst nach dem Sieg). Mit Androide sicher. Wer stattdessen „zum Schein zusagt“, bekommt Rohstoffe und Treibstoff, aber keinen Beweis | Echte Abwägung zwischen Beute und Story | `f_hal_imre` in `data/events.json` |
| Zwischensequenzen: Darstellung | Eigene Ansicht `CutscenePlayer`: schwarze Balken oben und unten (Letterbox), gezeichnete Szene aus vorhandenen Sprites (Kristall, Außenhüllen, Station, Saal mit allen Spezies, Faltung, Wrack), unten Sprecher und Text mit Schreibmaschine. Eigene Zeilen grün unter dem Vornamen des Captains, andere orange, Stimmen der Gefalteten violett und flackernd. Keine neuen Bilddateien | Passt zum Pixel-Stil, kostet keine neuen Assets, läuft auf dem Handy wie am PC | `scripts/view/cutscene_player.gd`, `Cutscenes.ARTS` |
| Zwischensequenzen: Wann | 13 Sequenzen: Aufbruch (neue Jagd), Sektor 2/3/4, nach jedem der vier Bosse, vor dem Finale, je Ende. Nicht im Prolog/Tutorial und nicht im Endlosmodus. Jede läuft von selbst nur beim **ersten Mal** (Lexikon, Art `cutscenes`), danach über SZENE ANSEHEN beim Fragment im Lexikon (auch im Hauptmenü). Antippen zeigt den Text ganz bzw. geht weiter, ÜBERSPRINGEN beendet sie; das Spiel ist solange pausiert, die Musik spielt die Ereignis-Stimmung | Wiederholte Runs sollen nicht ausgebremst werden | `data/cutscenes.json`, `ship_screen._play_cutscenes`, `CodexView`, `title_screen.gd` |
| Keine Einstellung „Zwischensequenzen: neue/immer/aus“ | Im Plan vorgesehen, nicht gebaut: Das Einstellungsfenster hat am PC keinen Platz für eine weitere Zeile. „Nur neue“ + ÜBERSPRINGEN + Wiederholen im Lexikon deckt die Fälle ab | Kein Umbau des Einstellungsfensters über Nacht | ggf. `settings_panel.gd` |
| Englisch | Alle neuen Texte übersetzt; `tools/i18n_check.py` sammelt jetzt auch `data/cutscenes.json`. Dabei vereinheitlicht: das Konkordat heißt englisch durchgehend „Concord“ (vorher gemischt mit „Concordat“) | Einheitliche Begriffe | `game/i18n/en.json` |
| Nebenbei behoben | Tests setzten Lexikon-Einträge nur im Speicher zurück, schrieben sie aber über `Codex.discover` in `codex.json`; jetzt `Codex.save()` nach dem Zurücksetzen. Infozeile stürzte ab, wenn nach dem Bosssieg (Zwischensequenz) kurz kein Kampf mehr lief. Zwei neue Zeilen nannten Ssael Varen „er“, sie ist Xenophysikerin | | `codex.gd`, `ship_screen._update_info`, `data/events.json` |

Prüfen: `run_tests.gd` (242 Tests, neu: drei Enden mit Beweis-Zähler, Faltkern-Ereignis je Sektor, Bevorzugung unbekannter Fragmente, Fragment-Liste und benannte Crew, Zwischensequenzen gültig und Gesehen-Merker), Rauchtests ohne neue Skriptfehler (der Boss-Rauchtest überspringt Zwischensequenzen und spielt bis zum Ende), `tools/i18n_check.py` vollständig; Bildschirmfotos aller 13 Sequenzen, der Faltkern-Dialoge und des Finales mit ausgegrautem drittem Ende unter xvfb angesehen.

**Offen:** Testspiel, ob die Sequenzen zu lang sind (je 1–3 Bilder, 1–3 Zeilen); ob 65 % für die heimliche Aufnahme fair sind; Sprachausgabe/Sound je Szene (derzeit nur Musik-Stimmung); weitere Szenen für Planeten-Fundstücke.
