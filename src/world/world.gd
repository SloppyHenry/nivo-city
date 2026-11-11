class_name World
extends Node
## Platzhalter-Welt für Phase 1: eine kleine Voxel-Demo (Laterne und Turm).
##
## Hier lassen sich Pixelgröße, Glow, Nebel, Helligkeit, Kontrast, Sättigung und
## Sichtfeld ausprobieren. Der Inhalt wird in Phase 2 durch die Stadt ersetzt.

const GROUND_SIZE: float = 208.0
const SETTINGS_MENU: PackedScene = preload("res://src/ui/settings_menu/settings_menu.tscn")
const HINT: String = "Die Stadt entsteht in Phase 2 · F1: Einstellungen · ESC: Menü"

const LAMP_VOXEL: float = 0.1
const TOWER_VOXEL: float = 0.5
const LAMP_ENERGY: float = 4.0
const WINDOW_ENERGY: float = 1.5
const LAMP_LIGHT_RANGE: float = 13.0
const LAMP_LIGHT_ENERGY: float = 2.0
const LAMP_HEIGHT: float = 4.9
const TOWER_POS := Vector3(-6.0, 0.0, -4.0)
const LAMP_POS := Vector3(3.0, 0.0, 2.0)
const LAMP_GRID := Vector3i(7, 52, 7)
const TOWER_GRID := Vector3i(10, 30, 10)
## Fester Startwert, damit die Fenster immer gleich verteilt sind.
const TOWER_SEED: int = 7
const WINDOW_ROW_START: int = 2
const WINDOW_ROW_END: int = 29
const WINDOW_ROW_STEP: int = 2
const WINDOW_COL_START: int = 1
const WINDOW_COL_END: int = 9
const WINDOW_COL_STEP: int = 2
const TOWER_FRONT_Z: int = 9
const TOWER_BACK_Z: int = 0
const TOWER_LEFT_X: int = 0
const TOWER_RIGHT_X: int = 9
const WINDOW_CHANCE: float = 0.45
const WARM_CHANCE: float = 0.6

@onready var _ground: MeshInstance3D = $PixelViewport/SubViewport/Scene3D/Ground
@onready var _demo: Node3D = $PixelViewport/SubViewport/Scene3D/Demo
@onready var _hint: Label = $Hud/HintLabel
@onready var _hud: CanvasLayer = $Hud

var _overlay: SettingsMenu = null


## Theme, Boden, Voxel-Demo und Licht anlegen; die Kamera steuert sich selbst.
func _ready() -> void:
	_hint.theme = NeonThemeBuilder.build()
	_hint.text = HINT
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_build_ground()
	_build_demo()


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


## Laterne und Turm als Voxel-Modelle plus eine warme Lampe über der Laterne.
func _build_demo() -> void:
	_add_model(_lamp_model(), LAMP_POS)
	_add_model(_tower_model(), TOWER_POS)
	var light := OmniLight3D.new()
	light.light_color = NeonPalette.LAMP_WARM
	light.omni_range = LAMP_LIGHT_RANGE
	light.light_energy = LAMP_LIGHT_ENERGY
	light.position = LAMP_POS + Vector3(0.0, LAMP_HEIGHT - 0.3, 0.0)
	_demo.add_child(light)


## Ein Voxel-Modell zum Mesh bauen und an eine Position stellen.
func _add_model(model: VoxelModel, pos: Vector3) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = VoxelMeshBuilder.build(model)
	inst.position = pos
	_demo.add_child(inst)


## Straßenlaterne: Mast, Fuß, Gehäuse, Leuchtfläche und Kappe.
func _lamp_model() -> VoxelModel:
	var model := VoxelModel.create(LAMP_GRID, LAMP_VOXEL)
	var pole: int = model.add_color(NeonPalette.CURB)
	var glow: int = model.add_color(NeonPalette.LAMP_WARM, LAMP_ENERGY)
	model.fill_box(Vector3i(3, 0, 3), Vector3i(3, 48, 3), pole)
	model.fill_box(Vector3i(2, 0, 2), Vector3i(4, 1, 4), pole)
	model.fill_box(Vector3i(1, 49, 1), Vector3i(5, 50, 5), pole)
	model.fill_box(Vector3i(2, 48, 2), Vector3i(4, 48, 4), glow)
	model.fill_box(Vector3i(2, 51, 2), Vector3i(4, 51, 4), pole)
	return model


## Kleiner Turm mit zufällig verteilten Fenstern an allen vier Seiten.
func _tower_model() -> VoxelModel:
	var model := VoxelModel.create(TOWER_GRID, TOWER_VOXEL)
	var wall: int = model.add_color(NeonPalette.BUILDING_BASE[0])
	var warm: int = model.add_color(NeonPalette.WINDOW_WARM, WINDOW_ENERGY)
	var cool: int = model.add_color(NeonPalette.WINDOW_COOL, WINDOW_ENERGY)
	model.fill_box(Vector3i.ZERO, TOWER_GRID - Vector3i.ONE, wall)
	var rng := RandomNumberGenerator.new()
	rng.seed = TOWER_SEED
	_tower_windows(model, rng, warm, cool)
	return model


## Fensterreihen in zwei Höhen: vorne, hinten, links und rechts.
func _tower_windows(
	model: VoxelModel,
	rng: RandomNumberGenerator,
	warm: int,
	cool: int
) -> void:
	for y: int in range(WINDOW_ROW_START, WINDOW_ROW_END, WINDOW_ROW_STEP):
		for x: int in range(WINDOW_COL_START, WINDOW_COL_END, WINDOW_COL_STEP):
			if rng.randf() < WINDOW_CHANCE:
				model.set_voxel(Vector3i(x, y, TOWER_FRONT_Z), _pick_window(rng, warm, cool))
				model.set_voxel(Vector3i(x, y, TOWER_BACK_Z), _pick_window(rng, warm, cool))
				model.set_voxel(Vector3i(TOWER_LEFT_X, y, x), _pick_window(rng, warm, cool))
				model.set_voxel(Vector3i(TOWER_RIGHT_X, y, x), _pick_window(rng, warm, cool))


## Fensterfarbe wählen: überwiegend warm, sonst kühl.
func _pick_window(rng: RandomNumberGenerator, warm: int, cool: int) -> int:
	if rng.randf() < WARM_CHANCE:
		return warm
	return cool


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
