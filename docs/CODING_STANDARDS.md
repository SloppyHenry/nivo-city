# Coding-Standards: kein Spaghetticode

Basis: der offizielle [GDScript Style Guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html). Ergänzend gelten diese **harten Regeln**.

## Harte Regeln (Verstoß = Schritt nicht fertig)

1. **Statische Typen überall.** Jede Variable, jeder Parameter, jeder Rückgabewert hat einen Typ (`var speed: float = 1.4`, `func go(path: String) -> void`). Das Projekt behandelt untypisierte Deklarationen als **Fehler**.
2. **Eine Datei, eine Aufgabe.** Max. **300 Zeilen pro Datei**, max. **40 Zeilen pro Funktion**, max. **6 Parameter**. Wird es mehr: aufteilen.
3. **Keine magischen Zahlen.** Zahlen mit Bedeutung sind `const` am Dateianfang oder `@export`-Felder einer Resource. Farben kommen **nur** aus `NeonPalette`.
4. **Keine fragilen Node-Pfade.** Verboten: `get_node("../../X")`, `$"../Foo/Bar"`. Erlaubt: `@export var target: Node3D`, eindeutige Namen `%PlayButton`, oder direkte Kinder `$Body`.
5. **Signal hoch, Aufruf runter.** Kein Kind greift auf Eltern- oder Geschwister-Interna zu.
6. **Kein globaler Zustand** außer den drei Autoloads (`EventBus`, `Settings`, `SceneRouter`).
7. **Kein globales `randf()`/`randi()`.** Immer eine übergebene `RandomNumberGenerator`-Instanz.
8. **Keine leeren `except`-artigen Ausweichstellen.** Fehler mit `push_error()` melden und sauber zurückkehren, nicht still verschlucken.
9. **Kein toter oder auskommentierter Code** im Commit.
10. **Jede `class_name`-Klasse und jede öffentliche Methode** bekommt einen `##`-Doc-Kommentar (Deutsch, 1–3 Zeilen).

## Benennung

| Was | Stil | Beispiel |
|---|---|---|
| Dateien & Ordner | `snake_case` | `traffic_light_controller.gd` |
| Klassen (`class_name`) | `PascalCase` | `TrafficLightController` |
| Nodes in Szenen | `PascalCase` | `PlayButton`, `Body` |
| Funktionen, Variablen | `snake_case` | `can_pedestrian_start()` |
| Private Mitglieder | `_snake_case` | `_elapsed` |
| Konstanten, Enum-Werte | `UPPER_SNAKE_CASE` | `MAX_CITIZENS`, `Phase.NS_GREEN` |
| Signale | Vergangenheit | `phase_changed`, `pressed_start` |

Szene und Skript heißen gleich: `main_menu.tscn` ↔ `main_menu.gd`.

## Reihenfolge im Skript (immer gleich)

```gdscript
@tool                                  # nur wenn nötig
class_name TrafficLightController
extends Node3D
## Doc-Kommentar: was diese Klasse tut.

signal phase_changed(phase: TrafficPhaseModel.Phase)

enum Mode { AUTOMATIC, MANUAL }

const MIN_GREEN_SECONDS: float = 6.0

@export var timing: TrafficTiming

var mode: Mode = Mode.AUTOMATIC

var _model: TrafficPhaseModel

@onready var _lights: Node3D = %Lights


func _ready() -> void:
	pass                               # 1. Built-in-Callbacks


func can_pedestrian_start(crossing_id: StringName, needed_seconds: float) -> bool:
	return false                       # 2. öffentliche Methoden


func _apply_phase() -> void:
	pass                               # 3. private Methoden
```

## Zustandsautomaten

Verhalten mit mehreren Zuständen (Bürger: Gehen/Warten/Queren/Stehen; Menü-Screens; Ampel) wird **nie** über verschachtelte `if`-Ketten mit Bool-Flags gelöst, sondern über ein `enum` + `match` (einfach) oder die generische `StateMachine` in `src/core/state_machine/` (komplex, ab Phase 6).

## Tests

- Reine Logik (`RefCounted`-Klassen) bekommt Unit-Tests in `tests/unit/test_<klasse>.gd`.
- Muster: siehe `tests/unit/test_neon_palette.gd`.
- Pflicht-Tests: `TrafficPhaseModel`, Settings-Serialisierung, `VoxelMeshBuilder` (Vertex-Anzahl), `CitizenProfile`-Generator (Verteilung), Fußgänger-Entscheidung „darf ich gehen?“.

## Qualitäts-Gate

```bash
./tools/check.sh
```

Prüft: alle Skripte und Szenen laden fehlerfrei, alle Tests grün, optional gdformat/gdlint.
**Ein Schritt ist erst fertig, wenn hier `ALLES GRÜN` steht.**

## Git

- Ein Commit pro abgeschlossenem Teilschritt, Nachricht im Format `feat(ui): Hauptmenü mit Fokus-Navigation` (Typen: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`).
- Vor jedem Commit: `./tools/check.sh`.
