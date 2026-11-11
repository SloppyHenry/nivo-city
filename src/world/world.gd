class_name World
extends Node
## Platzhalter-Welt für Phase 1: rotierende Neon-Würfel.
##
## Hier lassen sich Pixelgröße, Glow, Nebel, Helligkeit, Kontrast, Sättigung und
## Sichtfeld ausprobieren. Der Inhalt wird in Phase 2 durch die Stadt ersetzt.

const CUBE_COUNT: int = 5
const CUBE_SPACING: float = 2.5
const SPIN_SPEED: float = 0.8
const CUBE_ENERGY: float = 3.0
const GROUND_SIZE: float = 60.0
const CAMERA_POS: Vector3 = Vector3(0.0, 4.0, 10.0)
const SETTINGS_MENU: PackedScene = preload("res://src/ui/settings_menu/settings_menu.tscn")
const HINT: String = "Die Stadt entsteht in Phase 2 · F1: Einstellungen · ESC: Menü"

@onready var _scene_3d: Node3D = $PixelViewport/SubViewport/Scene3D
@onready var _camera: Camera3D = $PixelViewport/SubViewport/Scene3D/Camera3D
@onready var _ground: MeshInstance3D = $PixelViewport/SubViewport/Scene3D/Ground
@onready var _cubes_root: Node3D = $PixelViewport/SubViewport/Scene3D/NeonCubes
@onready var _hint: Label = $Hud/HintLabel
@onready var _hud: CanvasLayer = $Hud

var _cubes: Array[MeshInstance3D] = []
var _overlay: SettingsMenu = null


## Theme, Boden, Würfel, Lichter, Kamera und die Einstellungen verbinden.
func _ready() -> void:
	_hint.theme = NeonThemeBuilder.build()
	_hint.text = HINT
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_build_ground()
	_build_cubes()
	_build_lights()
	_camera.look_at_from_position(CAMERA_POS, Vector3.ZERO)
	Settings.changed.connect(_on_settings_changed)
	_apply_camera()


## Dunkler, rauher Boden als PlaneMesh.
func _build_ground() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.ASPHALT
	mat.roughness = 0.9
	mesh.material = mat
	_ground.mesh = mesh
	_ground.position = Vector3(0.0, -1.0, 0.0)


## Material mit Farbe und Leuchtkraft (Emission) für die Neon-Würfel.
func _make_glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = CUBE_ENERGY
	return mat


## Fünf leuchtende Würfel nebeneinander, leicht gedreht.
func _build_cubes() -> void:
	for i: int in CUBE_COUNT:
		var cube := MeshInstance3D.new()
		var box := BoxMesh.new()
		var color_index: int = i % NeonPalette.NEON_COLORS.size()
		box.material = _make_glow_material(NeonPalette.NEON_COLORS[color_index])
		cube.mesh = box
		cube.position = Vector3((float(i) - float(CUBE_COUNT - 1) * 0.5) * CUBE_SPACING, 0.0, 0.0)
		cube.rotation = Vector3(0.4 * float(i), 0.7 * float(i), 0.0)
		_cubes_root.add_child(cube)
		_cubes.append(cube)


## Zwei Neon-Lichter links und rechts über den Würfeln.
func _build_lights() -> void:
	_add_light(NeonPalette.NEON_PINK, Vector3(-3.0, 2.0, 2.0))
	_add_light(NeonPalette.NEON_CYAN, Vector3(3.0, 2.0, 2.0))


## Eine Omni-Lampe mit Farbe, Position, Reichweite und Energie.
func _add_light(color: Color, pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.position = pos
	light.omni_range = 8.0
	light.light_energy = 2.0
	_scene_3d.add_child(light)


## Würfel langsam um die eigene Achse drehen.
func _process(delta: float) -> void:
	for cube: MeshInstance3D in _cubes:
		cube.rotate_y(SPIN_SPEED * delta)
		cube.rotate_x(SPIN_SPEED * 0.5 * delta)


## Sichtfeld nur bei den Grafik-Optionen neu anwenden.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_apply_camera()


## FOV der Kamera aus den Einstellungen übernehmen.
func _apply_camera() -> void:
	_camera.fov = float(Settings.data.graphics.fov)


## F1 öffnet die Einstellungen als Overlay, ESC führt zurück ins Hauptmenü.
func _unhandled_input(event: InputEvent) -> void:
	if _overlay != null:
		return
	if event.is_action_pressed("open_settings"):
		get_viewport().set_input_as_handled()
		_open_settings()
		return
	if event.is_action_pressed("ui_cancel") and not SceneRouter.is_busy():
		get_viewport().set_input_as_handled()
		EventBus.returned_to_menu.emit()
		SceneRouter.go_to(SceneRouter.MAIN_MENU)


## Einstellungsmenü über die Welt legen; die Welt läuft weiter.
func _open_settings() -> void:
	_overlay = SETTINGS_MENU.instantiate() as SettingsMenu
	_hud.add_child(_overlay)
	_overlay.closed.connect(_on_settings_closed)


## Overlay wurde geschlossen.
func _on_settings_closed() -> void:
	_overlay = null
