# Konzept: Faltantrieb und Erkundung mehrerer Sternensysteme (später)

Idee vom 1.12.2026, noch nicht umgesetzt. Ziel: Das Spiel soll nicht nur aus Kämpfen bestehen; mit einem eigenen Faltantrieb öffnet sich eine größere, ruhigere Erkundungsebene, ähnlich wie in Space Haven.

## Grundidee

- **Heute:** eine Sprungkarte je Sektor, jeder Knoten ist ein Ereignis, Händler, Kampf oder Planet.
- **Mit Faltantrieb:** Die Karte bekommt eine zweite Ebene. Jeder Knoten ist ein **Sternensystem** mit eigener Systemkarte: Stern, 2–5 Planeten, Monde, Asteroidengürtel, Raumstationen, Wracks. Innerhalb eines Systems fliegt man ohne Sprung und ohne Treibstoff (oder mit sehr wenig), nur mit Zeit.
- **Der Faltantrieb** ist eine Nachbildung des Faltkerns der Jäger, gebaut aus den Daten von Ssael Varens Kristall. Er erlaubt Sprünge zwischen weiter entfernten Systemen (über mehrere Knoten hinweg) und das Ansteuern versteckter Systeme, die auf der normalen Karte nicht verbunden sind.

## Was man in einem System tun kann

| Ort | Tätigkeit | Nutzt vorhandenes System |
| --- | --- | --- |
| Planet | Landen, begehbare Karte (Außenteam), Rohstoffe abbauen, Ruinen, Überlebende | Planetenkarte aus dem Prolog (`PlanetState`), Ereignisketten |
| Asteroidengürtel | Rohstoffe abbauen (Zeit gegen Rohstoffe), Gefahr durch Einschläge | Feuer/Leck-System an Bord |
| Station | Handel, Crew anheuern, Aufträge, Ruf bei Fraktionen | Händler, Aufträge, Ruf-Flags |
| Wrack | Außenteam an Bord: Bergung, Fallen, Logbücher (Story) | Entern-System (Teleporter), Planetenkarte |
| Anomalie | Veyari/Androiden deuten sie, Story-Fragmente zum Faltkern | Spezies-Optionen in Ereignissen |

## Wie es zum Spiel passt (Vorschläge)

- **Jagd-Modus:** Erkundung kostet Zeit, die Jägerfront rückt weiter vor (z. B. jede zweite Aktion im System = 1 Frontschritt). So bleibt der Druck, aber man kann sich bewusst Zeit nehmen.
- **Endlos-Modus:** Hier lohnt sich die Erkundung am meisten. Ohne Front ist die Systemebene der Kern des Modus und gibt ihm den Inhalt, der ihm laut Überarbeitung fehlt.
- **Freischaltung:** Faltantrieb erst nach dem Sieg über das Jäger-Flaggschiff (Sektor 4) oder als seltener Fund ab Sektor 3; im Endlos-Modus z. B. ab Sektor 2. Alternativ als Freischaltung über Runs hinweg (nach erstem Sieg im Jagd-Modus von Anfang an im Endlos-Modus verfügbar).
- **Story:** Das Ende „Kristall nach Haven Prime“ könnte den Faltantrieb für das Konkordat und damit für den Endlos-Modus freischalten.
- **Stillfaltung (Story seit 3.12.2026):** Auf dem Kristall liegt Varens unfertige Rechnung für einen Faltsprung, bei dem keine Welt reißt (Fragment „Die Stillfaltung“). Ein eigener Faltantrieb sollte genau darauf aufbauen: Er faltet „still“, also ohne Opfer, aber unvollständig (etwa nur kurze Faltsprünge oder mit Risiko). Nach dem Ende „Die Namen der Welten“ liegt die Stillfaltung beim Rat; das wäre die passende Freischaltung für den Endlos-Modus. Die Gefalteten (Besatzungen der Jäger) könnten in der Systemebene als Begegnungen auftauchen.

## Offene Fragen

- Wann genau gibt es den Faltantrieb (Run-Fund, Freischaltung nach Sieg, nur Endlos)?
- Soll die Systemebene Zeit in Echtzeit kosten (Schiff fliegt sichtbar zwischen Planeten) oder rundenweise (Aktion = Zeitschritt)?
- Wie viel Wirtschaft (Abbau, Handel zwischen Stationen) ist gewünscht, ohne dass Treibstoff als knappe Ressource seinen Sinn verliert?

## Reihenfolge

Erst nach den aktuellen Schritten (Entern, Prolog mit Planetenkarte, Planeten-Ereignisketten, Bosse, Run-Protokoll). Die Planetenkarte wird bereits so gebaut, dass sie aus Bausteinen per Seed zusammengesetzt werden kann; das ist die Grundlage für viele Planeten pro System.
