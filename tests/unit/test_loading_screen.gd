extends "res://tests/test_case.gd"
## Unit-Tests für Ladeszen und Statusformatierung.

const SCENE_PATH: String = "res://src/ui/loading_screen/loading_screen.tscn"
const LoadingScript := preload("res://src/ui/loading_screen/loading_screen.gd")


## Der Fortschritt wird als Prozentzeile mit dem erwarteten Text formatiert.
func test_format_progress_returns_status_text() -> void:
	assert_eq(LoadingScript.format_progress(0.0), "LADE ... 0 %")
	assert_eq(LoadingScript.format_progress(0.42), "LADE ... 42 %")
	assert_eq(LoadingScript.format_progress(1.0), "LADE ... 100 %")


## Prozentwerte werden auf den gültigen Bereich begrenzt.
func test_progress_percent_is_clamped() -> void:
	assert_eq(LoadingScript.progress_percent(-0.5), 0)
	assert_eq(LoadingScript.progress_percent(0.425), 43)
	assert_eq(LoadingScript.progress_percent(2.0), 100)


## Die Szene lässt sich instanziieren und enthält die erwarteten Knoten.
func test_scene_instantiates_without_error() -> void:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	assert_true(packed != null, "Ladeszene muss als PackedScene laden.")
	if packed == null:
		return
	var screen: Control = packed.instantiate() as Control
	assert_true(screen != null, "Die Instanz muss ein Control sein.")
	if screen == null:
		return
	assert_true(screen.has_node("Background"), "Hintergrund fehlt.")
	assert_true(screen.has_node("Center/Panel/Title"), "Titel fehlt.")
	assert_true(screen.has_node("Center/Panel/ProgressBar"), "Fortschrittsbalken fehlt.")
	assert_true(screen.has_node("Center/Panel/StatusLabel"), "Statustext fehlt.")
	screen.free()


## Die Ladeszene ist als Startszene des Projekts eingetragen.
func test_loading_screen_is_main_scene() -> void:
	var main: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	assert_eq(main, SCENE_PATH)
