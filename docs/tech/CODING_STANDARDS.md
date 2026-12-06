# Coding standards

Based on the official [GDScript style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html),
plus these **hard rules**.

## Hard rules

1. **Static types everywhere.** Every variable, parameter and return value has a type
   (`var speed: float = 1.4`, `func go(path: String) -> void`). The project treats untyped
   declarations as **errors**.
2. **One file, one job.** At most **300 lines per file**, **40 lines per function**,
   **6 parameters**. If it gets bigger, split it.
3. **No magic numbers.** Meaningful numbers are `const` at the top of the file or `@export` fields
   of a Resource. Colors come **only** from `NeonPalette`.
4. **No fragile node paths.** Not allowed: `get_node("../../X")`, `$"../Foo/Bar"`. Allowed:
   `@export var target: Node3D`, unique names `%PlayButton`, or direct children `$Body`.
5. **Signals up, calls down.** No child reaches into the internals of its parent or siblings.
6. **No global state** apart from the three autoloads (`EventBus`, `Settings`, `SceneRouter`).
7. **No global `randf()`/`randi()`.** Always use a `RandomNumberGenerator` instance that is passed
   in.
8. **No silent fallbacks.** Report errors with `push_error()` and return cleanly instead of
   swallowing them.
9. **No dead or commented-out code** in a commit.
10. **Every `class_name` class and every public method** gets a `##` doc comment (English,
    1–3 lines).

## Naming

| What | Style | Example |
|---|---|---|
| Files and folders | `snake_case` | `traffic_light_controller.gd` |
| Classes (`class_name`) | `PascalCase` | `TrafficLightController` |
| Nodes in scenes | `PascalCase` | `PlayButton`, `Body` |
| Functions, variables | `snake_case` | `can_pedestrian_start()` |
| Private members | `_snake_case` | `_elapsed` |
| Constants, enum values | `UPPER_SNAKE_CASE` | `MAX_CITIZENS`, `Phase.NS_GREEN` |
| Signals | past tense | `phase_changed`, `pressed_start` |

Scene and script share a name: `main_menu.tscn` ↔ `main_menu.gd`.

## Order within a script

```gdscript
@tool                                  # only if needed
class_name TrafficLightController
extends Node3D
## Doc comment: what this class does.

signal phase_changed(phase: TrafficPhaseModel.Phase)

enum Mode { AUTOMATIC, MANUAL }

const MIN_GREEN_SECONDS: float = 6.0

@export var timing: TrafficTiming

var mode: Mode = Mode.AUTOMATIC

var _model: TrafficPhaseModel

@onready var _lights: Node3D = %Lights


func _ready() -> void:
	pass                               # 1. built-in callbacks


func can_pedestrian_start(crossing_id: StringName, needed_seconds: float) -> bool:
	return false                       # 2. public methods


func _apply_phase() -> void:
	pass                               # 3. private methods
```

## State machines

Behavior with several states (pedestrians walking/waiting/crossing/standing, menu screens, traffic
lights) is **never** built from nested `if` chains with bool flags. Use an `enum` + `match` for
simple cases or the generic state machine in `src/core/state_machine/` for complex ones.

## Tests

- Pure logic (`RefCounted` classes) gets unit tests in `tests/unit/test_<class>.gd`.
- Pattern: see `tests/unit/test_neon_palette.gd`.

## Quality gate

```bash
./tools/check.sh
```

Checks that all scripts and scenes load without errors, all tests pass, and gdformat/gdlint are
clean if installed. A change is done once it prints `ALL GREEN`.

## Git

- One commit per finished step, message like `feat(ui): main menu with focus navigation`
  (types: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`).
- Run `./tools/check.sh` before every commit.
