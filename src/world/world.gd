class_name World
extends Node
## Game world: contains the generated city, the camera and the HUD.
##
## Pixel size, glow, fog, brightness, contrast, saturation and field of view
## can be tried out here. [StreetBuilder] and [CityBuildings] build the city.

const SETTINGS_MENU: PackedScene = preload("res://src/ui/settings_menu/settings_menu.tscn")
## Hints as [key, verb] pairs ([KeyCap]); the pad texts are written in Xbox names.
const HINT: Array = [["WASD", "laufen"], ["V", "Ich/3. Person"], ["Esc", "Menü"]]
const DRIVE_HINT: Array = [
	["W/S", "Gas"],
	["A/D", "lenken"],
	["Leertaste", "Bremse"],
	["Maus", "umsehen"],
	["Mausrad", "Abstand"],
	["V", "Innen/Außen"],
	["F", "aussteigen"]
]
const WALK_HINT: Array = [
	["WASD", "laufen"],
	["Shift", "rennen"],
	["Leertaste", "springen"],
	["F", "einsteigen"],
	["X", "Taxi rufen"],
	["Maus L/R", "schlagen/schubsen"],
	["V", "Ich/3. Person"],
	["Esc", "Pause"]
]
const PAD_HINT: Array = [["L-Stick", "laufen"], ["View", "Ich/3. Person"], ["Start", "Menü"]]
const PAD_DRIVE_HINT: Array = [
	["RT/LT", "Gas"],
	["L-Stick", "lenken"],
	["X", "Bremse"],
	["RB", "Abstand"],
	["View", "Innen/Außen"],
	["Y", "aussteigen"]
]
const BOAT_HINT: Array = [
	["W/S", "Gas"], ["A/D", "lenken"], ["Q/E", "umsehen"], ["V", "Innen/Außen"], ["F", "aussteigen"]
]
const PAD_BOAT_HINT: Array = [
	["RT/LT", "Gas"], ["L-Stick", "lenken"], ["View", "Innen/Außen"], ["Y", "aussteigen"]
]
const TAXI_HINT: Array = [["V", "Innen/Außen"], ["F/ESC", "aussteigen"]]
const PAD_TAXI_HINT: Array = [["View", "Innen/Außen"], ["Y/B", "aussteigen"]]
const PAD_WALK_HINT: Array = [
	["L-Stick", "laufen"],
	["A", "springen"],
	["L3", "rennen"],
	["Y", "einsteigen"],
	["RT/LT", "schlagen/schubsen"],
	["View", "Ich/3. Person"],
	["Start", "Pause"]
]

@onready var _hint: Label = $Hud/HintLabel
@onready var _hud: CanvasLayer = $Hud

var _overlay: SettingsMenu = null


## Create theme and hint; the city and the camera control themselves.
func _ready() -> void:
	_hint.theme = UiTheme.build()
	InputHint.attach(_hint, KeyCap.join(HINT), KeyCap.join(PAD_HINT))
	HudHint.attach(_hint)
	_build_life()
	_setup_driving()
	GameSetup.attach(self)
	_setup_live_reload()
	DistrictAmbience.attach(self)


## The next scene shows other houses: the models of this city (gigabytes on a big map) go.
func _exit_tree() -> void:
	BuildingAssets.clear_cache()
	SnowCapQueue.forget()
	ParkedCarBake.forget()


## Put lamps, traffic lights, furniture and signs onto the finished street network.
func _build_life() -> void:
	var scene: Node3D = $PixelViewport/SubViewport/Scene3D
	var streets: StreetBuilder = scene.get_node("Streets") as StreetBuilder
	var buildings: CityBuildings = scene.get_node("Buildings") as CityBuildings
	var life: CityLife = scene.get_node("CityLife") as CityLife
	life.defer_traffic = true
	life.build(streets.graph, streets.plan, buildings.placements, streets.lamp_layout)
	KitLamps.light(life.lamps.budget, buildings.kit)
	CityNeon.attach(scene, buildings.placements, life.lamps.budget)
	DensityControl.attach(life)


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
	UnderwaterHaze.attach(camera)
	drive.setup(camera, city, view)
	var modes := PlayerModeSwitch.new()
	modes.name = "PlayerModeSwitch"
	add_child(modes)
	modes.setup(camera, city, drive)
	add_child(PlayerStrike.new(modes, city, drive.impact))
	modes.mode_changed.connect(_on_mode_changed)
	var swim_hint := SwimHint.new()
	swim_hint.name = "SwimHint"
	swim_hint.setup(modes, _hint)
	swim_hint.dry_again.connect(func() -> void: _on_mode_changed(modes.mode))
	add_child(swim_hint)
	var car_exit := CarWaterExit.new()
	car_exit.setup(modes, drive)
	add_child(car_exit)
	var prompt := ActionPrompt.new()
	prompt.name = "ActionPrompt"
	prompt.source = modes.can_enter
	_hud.add_child(prompt)


## Hint text depending on the mode (on foot, car, taxi).
func _on_mode_changed(mode: PlayerModeSwitch.Mode) -> void:
	var texts: Array[String] = [KeyCap.join(HINT), KeyCap.join(PAD_HINT)]
	if mode == PlayerModeSwitch.Mode.FUSS:
		texts = [KeyCap.join(WALK_HINT), KeyCap.join(PAD_WALK_HINT)]
	elif mode == PlayerModeSwitch.Mode.AUTO:
		texts = [KeyCap.join(DRIVE_HINT), KeyCap.join(PAD_DRIVE_HINT)]
	elif mode == PlayerModeSwitch.Mode.TAXI:
		texts = [KeyCap.join(TAXI_HINT), KeyCap.join(PAD_TAXI_HINT)]
	elif mode == PlayerModeSwitch.Mode.BOOT:
		texts = [KeyCap.join(BOAT_HINT), KeyCap.join(PAD_BOAT_HINT)]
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
		if EscapeChain.take(get_tree()):
			return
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
