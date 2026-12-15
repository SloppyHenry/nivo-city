class_name World
extends Node
## Game world: contains the generated city, the camera and the HUD.
##
## Pixel size, glow, fog, brightness, contrast, saturation and field of view
## can be tried out here. [StreetBuilder] and [CityBuildings] build the city.

const SETTINGS_MENU: PackedScene = preload("res://src/ui/settings_menu/settings_menu.tscn")
const HINT: String = (
	"WASD: bewegen · Mausrad: zoomen · Q/E: drehen · "
	+ "Leertaste: schneller · G: zu Fuß · C/Klick: Auto · O: Einstellungen · ESC: Menü"
)
const DRIVE_HINT: String = (
	"W/S: Gas · A/D: lenken · Leertaste: Bremse · H: Hupe · V: Innen/Außen · "
	+ "C/E: aussteigen · G/ESC: Vogel"
)
const WALK_HINT: String = "WASD: laufen · Maus: umsehen · Shift: rennen · C/E: einsteigen · X: Taxi rufen · G/ESC: Vogel"
const PAD_HINT := "L/R-Stick: Kamera · LT/RT: Zoom · View: zu Fuß · Y: Auto · Start: Menü"
const PAD_DRIVE_HINT := (
	"RT/LT: Gas · L-Stick: lenken · L3: Innen/Außen · X: Bremse · " + "Y: aussteigen · View: Vogel"
)
const TAXI_HINT := "V: Innen/Außen · E/ESC: aussteigen"
const PAD_WALK_HINT := "L-Stick: laufen · R-Stick: umsehen · A: rennen · Y: einsteigen · View: Vogel"

@onready var _hint: Label = $Hud/HintLabel
@onready var _hud: CanvasLayer = $Hud

var _overlay: SettingsMenu = null


## Create theme and hint; the city and the camera control themselves.
func _ready() -> void:
	_hint.theme = NeonThemeBuilder.build()
	InputHint.attach(_hint, HINT, PAD_HINT)
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	_hint.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	_hint.add_theme_constant_override("outline_size", 4)
	HudHint.attach(_hint)
	_build_life()
	_setup_driving()
	GameSetup.attach(self)
	_setup_live_reload()
	var ambience := LoopPlayer.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.start_loop(SoundPaths.AMBIENCE, &"Ambience", SoundPaths.AMBIENCE_DB)


## Put lamps, traffic lights, furniture and signs onto the finished street network.
func _build_life() -> void:
	var scene: Node3D = $PixelViewport/SubViewport/Scene3D
	var streets: StreetBuilder = scene.get_node("Streets") as StreetBuilder
	var buildings: CityBuildings = scene.get_node("Buildings") as CityBuildings
	var life: CityLife = scene.get_node("CityLife") as CityLife
	life.defer_traffic = true
	life.build(streets.graph, streets.plan, buildings.placements, streets.lamp_layout)


## Debug: rebuild the streets as soon as the street editor saves the overrides.
func _setup_live_reload() -> void:
	if not OS.is_debug_build():
		return
	var live := StreetLiveReload.new()
	live.name = "StreetLiveReload"
	add_child(live)
	live.watch($PixelViewport/SubViewport/Scene3D/Streets as StreetBuilder)
	live.reloaded.connect(_on_streets_reloaded)


## Short hint after reloading.
func _on_streets_reloaded(edges: int) -> void:
	var text := "Straßen neu geladen (%d Kanten) · Gebäude/Verkehr erst nach Neustart" % edges
	InputHint.attach(_hint, text, text)


## Create the player car controls and mode switch and keep the hint text in sync.
func _setup_driving() -> void:
	var view: SubViewport = $PixelViewport/SubViewport
	var city: CityLife = view.get_node("Scene3D/CityLife") as CityLife
	var camera: DebugCamera = view.get_node("Scene3D/Camera3D") as DebugCamera
	var drive := DriveController.new()
	drive.name = "DriveController"
	add_child(drive)
	camera.walls = city.walls
	drive.setup(camera, city, view)
	var modes := PlayerModeSwitch.new()
	modes.name = "PlayerModeSwitch"
	add_child(modes)
	modes.setup(camera, city, drive)
	modes.mode_changed.connect(_on_mode_changed)


## Hint text and mouse selection depending on the mode (bird's eye, on foot, car).
func _on_mode_changed(mode: PlayerModeSwitch.Mode) -> void:
	var drive: DriveController = $DriveController as DriveController
	drive.picking = mode == PlayerModeSwitch.Mode.VOGEL
	var texts: Array[String] = [HINT, PAD_HINT]
	if mode == PlayerModeSwitch.Mode.FUSS:
		texts = [WALK_HINT, PAD_WALK_HINT]
	elif mode == PlayerModeSwitch.Mode.AUTO:
		texts = [DRIVE_HINT, PAD_DRIVE_HINT]
	elif mode == PlayerModeSwitch.Mode.TAXI:
		texts = [TAXI_HINT, TAXI_HINT.replace("V:", "L3:").replace("E/ESC", "Y/B")]
	if not ($PlayerModeSwitch as PlayerModeSwitch).bird_allowed:
		texts[0] = texts[0].replace("G/ESC: Vogel", "Esc: Pause")
		texts[1] = texts[1].replace("View: Vogel", "Start: Pause")
	InputHint.attach(_hint, texts[0], texts[1])


## O opens the settings as an overlay, ESC returns to the main menu.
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


## Lay the settings menu over the world; the world keeps running.
func _open_settings() -> void:
	_overlay = SETTINGS_MENU.instantiate() as SettingsMenu
	_hud.add_child(_overlay)
	_overlay.closed.connect(_on_settings_closed)


## Overlay wurde geschlossen.
func _on_settings_closed() -> void:
	_overlay = null
