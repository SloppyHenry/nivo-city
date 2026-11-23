class_name BuildSwitch
extends RefCounted
## Regeln für das Umschalten Bauen ↔ Spielen (rein, testbar): welcher Modus nach der
## Umschalttaste folgt und was in welchem Modus läuft. Die Umsetzung macht [BuildMode].

enum Mode { BAUEN, SPIELEN }


## Modus nach Druck auf die Umschalttaste.
static func toggled(mode: Mode) -> Mode:
	return Mode.SPIELEN if mode == Mode.BAUEN else Mode.BAUEN


## Laufen Bürger:innen, Verkehr, Fahrsteuerung und Vogelkamera in diesem Modus?
static func play_runs(mode: Mode) -> bool:
	return mode == Mode.SPIELEN


## Sind Bau-Kamera, Dock, Plan, Überlagerung und Fernstufe in diesem Modus aktiv?
static func build_ui(mode: Mode) -> bool:
	return mode == Mode.BAUEN
