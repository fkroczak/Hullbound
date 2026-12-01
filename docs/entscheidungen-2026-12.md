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
