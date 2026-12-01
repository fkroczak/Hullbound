class_name Sensors
extends RefCounted
## Was die eigenen Sensoren zeigen (Stufe = Energie in den Sensoren, mehr Energie = mehr Sicht).
##
## Im Kampf, am Gegnerschiff: 0 = nur der Grundriss, 1 = welcher Raum welches System ist,
## 2 = zusätzlich die Besatzung, 3 = zusätzlich die Energie je System.
##
## Auf der Sternenkarte: Notrufe sind distress_range Sprünge weit zu sehen (Stufe + 1), ab Stufe 2
## zeigt die Karte, was in unbekannten Systemen wartet (Gegner, Ereignis, leer), scan_range Sprünge
## weit (Stufe − 1).
##
## Planeten-Scan (Infofeld eines Planeten auf der Karte, Texte unter `scan` in
## data/planet_events.json): ab Stufe 1 Klima, ab 2 Lebenszeichen und Gefahr, ab 3 was dort zu
## holen ist.

const ROOMS := 1
const CREW := 2
const POWER := 3
## Planeten-Scan: ab welcher Stufe welche Zeile erscheint.
const PLANET_LINES := {"klima": 1, "leben": 2, "gefahr": 2, "fund": 3}


static func shows_rooms(level: int) -> bool:
	return level >= ROOMS


static func shows_crew(level: int) -> bool:
	return level >= CREW


static func shows_power(level: int) -> bool:
	return level >= POWER


## So viele Sprünge weit sind Notrufe auf der Karte zu sehen.
static func distress_range(level: int) -> int:
	return level + 1


## So viele Sprünge weit zeigt die Karte den Typ unbekannter Systeme (0 = gar nicht).
static func scan_range(level: int) -> int:
	return maxi(level - 1, 0)


## Planeten-Scan: die Zeilen aus `scan` ({klima, leben, gefahr, fund}), die bei dieser Stufe zu sehen
## sind, als [Schlüssel, Text].
static func planet_lines(scan: Dictionary, level: int) -> Array:
	var out := []
	for key: String in ["klima", "leben", "gefahr", "fund"]:
		if level >= int(PLANET_LINES[key]) and scan.has(key):
			out.append([key, str(scan[key])])
	return out
