# Godot 4 cheat sheet (version 4.7)

Godot 3 and Godot 4 are easy to mix up, especially in older tutorials. **The left column is wrong
in this project.**

| ❌ Godot 3 | ✅ Godot 4 |
|---|---|
| `extends Spatial` | `extends Node3D` |
| `KinematicBody`, `KinematicBody2D` | `CharacterBody3D`, `CharacterBody2D` |
| `export var x = 1` | `@export var x: int = 1` |
| `onready var b = $B` | `@onready var b: Button = $B` |
| `tool` | `@tool` |
| `yield(get_tree().create_timer(1), "timeout")` | `await get_tree().create_timer(1.0).timeout` |
| `connect("pressed", self, "_on_pressed")` | `pressed.connect(_on_pressed)` |
| `emit_signal("died", 3)` | `died.emit(3)` |
| `scene.instance()` | `scene.instantiate()` |
| `rand_range(a, b)` | `rng.randf_range(a, b)` (own RNG instance) |
| `PoolStringArray`, `PoolVector3Array` | `PackedStringArray`, `PackedVector3Array` |
| `var x setget set_x` | `var x: int: set = _set_x` |
| `File.new()` / `Directory.new()` | `FileAccess.open(...)` / `DirAccess.open(...)` |
| `OS.get_ticks_msec()` | `Time.get_ticks_msec()` |
| `OS.window_fullscreen = true` | `DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)` |
| `get_tree().change_scene("res://x.tscn")` | `get_tree().change_scene_to_file("res://x.tscn")` |
| `SpatialMaterial` | `StandardMaterial3D` |
| `Particles` | `GPUParticles3D` |
| `translation` | `position` |
| `rect_size`, `rect_position` | `size`, `position` |
| `deg2rad()` | `deg_to_rad()` |
| `stepify()` | `snappedf()` |
| `.empty()` | `.is_empty()` |
| `funcref(obj, "m")` | `obj.m` (Callable) or `Callable(obj, "m")` |

## Common snippets

```gdscript
# Load and instantiate a scene
const SETTINGS_MENU_SCENE: PackedScene = preload("res://src/ui/settings_menu/settings_menu.tscn")
var menu: SettingsMenu = SETTINGS_MENU_SCENE.instantiate()
add_child(menu)

# Tween (fade)
var tween: Tween = create_tween()
tween.tween_property(fade_rect, "modulate:a", 1.0, 0.25)
await tween.finished

# Focus navigation for keyboard/gamepad
%StartButton.grab_focus()

# Audio bus volume (linear 0..1)
AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(0.8))

# VSync
DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)

# Save settings
var cfg := ConfigFile.new()
cfg.set_value("video", "fullscreen", true)
cfg.save("user://settings.cfg")

# Glowing material
var mat := StandardMaterial3D.new()
mat.albedo_color = NeonPalette.NEON_PINK
mat.emission_enabled = true
mat.emission = NeonPalette.NEON_PINK
mat.emission_energy_multiplier = 3.0
```

## Command line

```bash
godot --headless --path . --import                         # import the project
godot --headless --path . -s res://tools/parse_all.gd      # check all scripts
godot --headless --path . -s res://tests/test_runner.gd    # tests
godot --path .                                             # run the game
godot --path . --editor                                    # open the editor
```

Dev tools that name game classes (`BuildingAssets`, `VehicleModels`, …) print
"Identifier not found: Settings" and "Failed to compile depended scripts" when
started directly with `--script`: Godot compiles the main script before the
autoloads are registered. Start them through `tools/dev/start.gd`, which loads the
tool after the first frame:

```bash
godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/perf_driver.gd raw
```

## Static typing (required here)

```gdscript
var count: int = 0
var names: Array[String] = []
var lookup: Dictionary[StringName, float] = {}   # typed dictionaries exist since 4.4
func get_speed() -> float:
	return _speed
for child: Node in get_children():
	pass
```
