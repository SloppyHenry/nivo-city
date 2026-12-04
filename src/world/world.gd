class_name World
extends Node
## Spielwelt: enthält die generierte Stadt, die Kamera und das HUD.
##
## Hier lassen sich Pixelgröße, Glow, Nebel, Helligkeit, Kontrast, Sättigung und
## Sichtfeld ausprobieren. Die Stadt bauen [StreetBuilder] und [CityBuildings] (neue Stadt seit E4).

const SETTINGS_MENU: PackedScene = preload("res://src/ui/settings_menu/settings_menu.tscn")
const HINT: String = (
	"WASD: bewegen · Mausrad: zoomen · Q/E: drehen · "
	+ "Leertaste: schneller · G: zu Fuß · C/Klick: Auto · O: Einstellungen · ESC: Menü"
)
const DRIVE_HINT: String = (
	"W/S: Gas · A/D: lenken · Leertaste: Bremse · H: Hupe · " + "C/E: aussteigen · G/ESC: Vogel"
)
const WALK_HINT: String = "WASD: laufen · Maus: umsehen · Shift: rennen · C/E: einsteigen · G/ESC: Vogel"
const PAD_HINT := "L/R-Stick: Kamera · LT/RT: Zoom · View: zu Fuß · Y: Auto · Start: Menü"
const PAD_DRIVE_HINT := "RT/LT: Gas · L-Stick: lenken · X: Bremse · Y: aussteigen · View: Vogel"
const PAD_WALK_HINT := "L-Stick: laufen · R-Stick: umsehen · A: rennen · Y: einsteigen · View: Vogel"

@onready var _hint: Label = $Hud/HintLabel
@onready var _hud: CanvasLayer = $Hud

var _overlay: SettingsMenu = null


## Theme und Hint anlegen; die Stadt und die Kamera steuern sich selbst.
func _ready() -> void:
	_hint.theme = NeonThemeBuilder.build()
	InputHint.attach(_hint, HINT, PAD_HINT)
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	_hint.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	_hint.add_theme_constant_override("outline_size", 4)
	_build_life()
	_setup_driving()
	GameSetup.attach(self)
	_setup_live_reload()
	var ambience := LoopPlayer.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.start_loop(SoundPaths.AMBIENCE, &"Ambience", SoundPaths.AMBIENCE_DB)


## Laternen, Ampeln, Möbel und Schilder auf das fertige Straßennetz stellen.
func _build_life() -> void:
	var scene: Node3D = $PixelViewport/SubViewport/Scene3D
	var streets: StreetBuilder = scene.get_node("Streets") as StreetBuilder
	var buildings: CityBuildings = scene.get_node("Buildings") as CityBuildings
	var life: CityLife = scene.get_node("CityLife") as CityLife
	life.defer_traffic = true
	life.build(streets.graph, streets.plan, buildings.placements, streets.lamp_layout)


## Debug: Straßen neu bauen, sobald der Straßeneditor die Overrides speichert.
func _setup_live_reload() -> void:
	if not OS.is_debug_build():
		return
	var live := StreetLiveReload.new()
	live.name = "StreetLiveReload"
	add_child(live)
	live.watch($PixelViewport/SubViewport/Scene3D/Streets as StreetBuilder)
	live.reloaded.connect(_on_streets_reloaded)


## Kurzer Hinweis nach dem Neuladen.
func _on_streets_reloaded(edges: int) -> void:
	var text := "Straßen neu geladen (%d Kanten) · Gebäude/Verkehr erst nach Neustart" % edges
	InputHint.attach(_hint, text, text)


## Spielerauto-Steuerung und Moduswechsel anlegen und den Hinweistext mitführen.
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


## Hinweistext und Mausauswahl je nach Modus (Vogel, zu Fuß, Auto).
func _on_mode_changed(mode: PlayerModeSwitch.Mode) -> void:
	var drive: DriveController = $DriveController as DriveController
	drive.picking = mode == PlayerModeSwitch.Mode.VOGEL
	var texts: Array[String] = [HINT, PAD_HINT]
	if mode == PlayerModeSwitch.Mode.FUSS:
		texts = [WALK_HINT, PAD_WALK_HINT]
	elif mode == PlayerModeSwitch.Mode.AUTO:
		texts = [DRIVE_HINT, PAD_DRIVE_HINT]
	if not ($PlayerModeSwitch as PlayerModeSwitch).bird_allowed:
		texts[0] = texts[0].replace("G/ESC: Vogel", "Esc: Pause")
		texts[1] = texts[1].replace("View: Vogel", "Start: Pause")
	InputHint.attach(_hint, texts[0], texts[1])


## O öffnet die Einstellungen als Overlay, ESC führt zurück ins Hauptmenü.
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
