# Plan: Mehr Story um den Faltkern, Zwischensequenzen (Nachtarbeit 2./3.12.2026)

Auftrag Spielleiter (2.12.2026 abends): „Mehr Story um den Faltantrieb einbauen? Zwischensequenzen? Du arbeitest
bis morgen früh selbständig. Dokumentiere alles.“ Dieser Plan ist zugleich der Arbeitsstand: Wird die Arbeit
unterbrochen, geht es beim ersten offenen Punkt weiter. Entscheidungen stehen am Ende von
`docs/entscheidungen-2026-12.md` (Abschnitt „Faltkern-Story und Zwischensequenzen“).

## Story-Erweiterung (Kurzfassung)

Bisher: Der Faltkern faltet Welten übereinander, bei jedem Sprung stirbt eine (Ssael Varen). Eine Werft des
Konkordats baut die Jägerflotte, die Werftkommission (Direktor Hal-Imre) will den Kristall unbeschädigt.

Neu (passt zu allem Bisherigen, nichts wird zurückgenommen):

- **Die Gefalteten:** Die Besatzungen der Jäger sind keine Spezies des Konkordats. Es sind Überlebende der
  gefalteten Welten, im letzten Augenblick an der Faltnaht herausgerissen und an den Faltkern gebunden. Darum
  klingt die Stimme der Flotte „weder wie ein Mensch noch wie eine Maschine“.
- **Was auf dem Kristall ist:** (1) Varens Messung der 212 Faltechos, das einzige Zeugnis, dass diese Welten
  existierten. Die Gefalteten wollen es zurück: „Ihr tragt, was uns gehört.“ (2) Die Namen der Kommission.
  (3) Varens unfertige **Stillfaltung**, eine Rechnung für das Falten, ohne dass eine Welt reißt. Die Kommission
  braucht sie, um den Faltkern als „sauber“ an alle Spezies zu verkaufen; darum „unbeschädigt bergen“.
- **Iyen Thal**, Varens Kollegin, lebt versteckt und kann eine Schicht des Kristalls lesen.
- **Hal-Imre** meldet sich selbst und macht ein Angebot. Wer das Gespräch aufzeichnet, hat einen Beweis.
- **Drittes Ende „Die Namen der Welten“:** Mit genug Beweisen (über Runs hinweg gesammelt) stellt man Hal-Imre
  vor dem Rat; die 212 Welten werden benannt, die Gefalteten legen die Waffen nieder.

## Arbeitsschritte

- [x] 1. Story-Fragmente (Kapitel „Der Faltkern“) in `data/story.json`, drittes End-Fragment
- [x] 2. Zwischensequenzen: Datenformat `data/cutscenes.json`, Ansicht `CutscenePlayer` (Letterbox, gezeichnete
      Pixelszenen mit vorhandenen Sprites, Sprecher, Schreibmaschinentext, Antippen = weiter, ÜBERSPRINGEN)
- [x] 3. Auslöser: Start einer Jagd, Sektor 2–4, nach jedem Boss, vor dem Finale, je Ende. Einmal gesehen wird
      gemerkt (Lexikon); ~~Einstellung „Zwischensequenzen: neue / immer / aus“~~ (verworfen, siehe Entscheidungen)
- [x] 4. Faltkern-Ereignisse (Pool `faltkern`, `from_sector`): je Sektor der Jagd genau eines auf der Karte,
      bevorzugt mit noch unbekanntem Fragment
- [x] 5. Finale: drittes Ende mit Bedingung `requires.story` (fehlende Beweise ausgegraut mit Zähler)
- [x] 6. Lexikon: Zwischensequenzen aus dem Reiter GESCHICHTE erneut ansehen
- [x] 7. Übersetzungen (en), Tests, Rauchtests, Bildschirmfotos unter xvfb
- [x] 8. Doku: GDD (Story-Bogen), Entscheidungen, README, Konzept Faltantrieb (Bezug zur Stillfaltung)

## Stand 3.12.2026 früh

Alle Schritte erledigt (Commits auf `ccr-458850f6-bhzmgw`). Was wo steht: `docs/entscheidungen-2026-12.md`,
Abschnitt „Faltkern-Story und Zwischensequenzen“. Offene Punkte stehen dort unter **Offen**.
