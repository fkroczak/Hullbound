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

## Umsetzung (wird laufend ergänzt)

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

- **Notsignal ohne Zeitkosten:** Ein Notsignal kostet nichts und rückt die Front nicht vor; wer bei „Um Treibstoff bitten“ (+1) landet, kann beliebig oft funken. Vorschlag: In der Jagd kostet ein Notsignal einen Frontschritt (passt zu „Zeit als Preis“ im GDD).
- **Alle Waffen ins Lager:** Im Schiffsausbau lassen sich alle Waffen einlagern; der nächste Kampf ist dann nur durch Flucht zu überstehen. Vorschlag: mindestens eine Waffe muss eingebaut bleiben.
- **Treibstoff gegen Hülle beim letzten Treibstoff:** Händler und Reparaturstation tauschen auch den letzten Treibstoff gegen Hülle. Das ist erlaubt (Notsignal bleibt), könnte aber eine Warnung vertragen.
- **Crew anheuern ohne freie Kachel:** Händler zieht die Rohstoffe vor dem Einsteigen ab; scheitert das Einsteigen, wären sie weg. Mit höchstens 8 Personen und mehr freien Kacheln derzeit nicht erreichbar, nur zur Kenntnis.
- **Für Entern Schritt 2:** Enterer (`ShipState.intruders`) werden nicht gespeichert und bleiben nach Kampfende an Bord; beim Kampfende bzw. Sprung sollte festgelegt werden, was mit ihnen passiert.
