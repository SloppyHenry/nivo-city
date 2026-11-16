class_name World
extends Node
## Spielwelt: enthält die generierte Stadt, die Kamera und das HUD.
##
## Hier lassen sich Pixelgröße, Glow, Nebel, Helligkeit, Kontrast, Sättigung und
## Sichtfeld ausprobieren. Die Stadt baut der [CityGenerator] selbst.

const SETTINGS_MENU: PackedScene = preload("res://src/ui/settings_menu/settings_menu.tscn")
const HINT: String = "F1: Einstellungen · ESC: Menü · Klick auf ein Auto oder F2: fahren"
const DRIVE_HINT: String = "W/S: Gas · A/D: lenken · Leertaste: Bremse · H: Hupe · F2/ESC: aussteigen"

@onready var _hint: Label = $Hud/HintLabel
@onready var _hud: CanvasLayer = $Hud

var _overlay: SettingsMenu = null


## Theme und Hint anlegen; die Stadt und die Kamera steuern sich selbst.
func _ready() -> void:
	_hint.theme = NeonThemeBuilder.build()
	_hint.text = HINT
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_setup_driving()
	_setup_ground()
	_setup_roads()
	_setup_landscape()
	var ambience := LoopPlayer.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.start_loop(SoundPaths.AMBIENCE, &"Ambience", SoundPaths.AMBIENCE_DB)


## Spielerauto-Steuerung anlegen und den Hinweistext mitführen.
func _setup_driving() -> void:
	var view: SubViewport = $PixelViewport/SubViewport
	var city: CityGenerator = view.get_node("Scene3D/City") as CityGenerator
	var camera: DebugCamera = view.get_node("Scene3D/Camera3D") as DebugCamera
	var drive := DriveController.new()
	drive.name = "DriveController"
	add_child(drive)
	drive.setup(camera, city, view)
	drive.driving_changed.connect(_on_driving_changed)


## Kamera-Höhenfeld setzen: die Debug-Kamera bleibt mindestens 2 m über dem Gelände.
func _setup_ground() -> void:
	var scene: Node3D = $PixelViewport/SubViewport/Scene3D
	var camera: DebugCamera = scene.get_node("Camera3D") as DebugCamera
	var terrain: TerrainStreamer = scene.get_node("Terrain") as TerrainStreamer
	camera.ground = terrain.height_field()


## Regionsstraßen rendern: holt sich Pfade, Profile und Höhenfeld vom Terrain-Knoten.
func _setup_roads() -> void:
	var scene: Node3D = $PixelViewport/SubViewport/Scene3D
	var terrain: TerrainStreamer = scene.get_node("Terrain") as TerrainStreamer
	var roads_node: RoadBuilderRegion = scene.get_node("Roads") as RoadBuilderRegion
	roads_node.setup(terrain.region_roads(), terrain.height_field())


## Landschafts-Inhalt der Geländekacheln anlegen (W3): Karte, Landnutzung und
## Höhenfeld kommen vom Terrain-Knoten.
func _setup_landscape() -> void:
	var scene: Node3D = $PixelViewport/SubViewport/Scene3D
	var terrain: TerrainStreamer = scene.get_node("Terrain") as TerrainStreamer
	var landscape: LandscapeStreamer = scene.get_node("Landscape") as LandscapeStreamer
	landscape.setup(terrain.map_data, terrain.land_uses(), terrain.height_field(), terrain)


## Hinweistext je nach Fahrmodus.
func _on_driving_changed(active: bool) -> void:
	_hint.text = DRIVE_HINT if active else HINT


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
