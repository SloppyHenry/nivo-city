class_name WorldLoadScreen
extends CanvasLayer
## Ladebildschirm vor jedem Weg in die Welt: Titel, benannter Schritt, Fortschrittsbalken.
## Liegt über allem, nimmt Eingaben an sich und zeichnet auch während blockierender
## Aufbauschritte ([LoadReport]). Den Ablauf steuert [WorldLoader].

const LAYER := 99
const FADE_TIME := 0.35
const BAR_SIZE := Vector2(320.0, 6.0)

## Der offene Ladebildschirm; null = keiner.
static var current: WorldLoadScreen = null

## Anteil 0..1, der zuletzt angezeigt wurde (läuft nie zurück).
var fraction := 0.0
## true, sobald die Welt vollständig steht (dann darf die Sitzung ins Spielen wechseln).
var world_ready := false
## Alle angezeigten Schrittnamen in Reihenfolge (Messung und Tests).
var steps: PackedStringArray = []
## Beginn je Schritt in ms seit Programmstart (Messung).
var step_ms: PackedInt64Array = []

var _root := Control.new()
var _step := Label.new()
var _percent := Label.new()
var _bar := ProgressBar.new()


## Öffnet den Bildschirm unter [param parent] (oder liefert den schon offenen).
static func open(parent: Node) -> WorldLoadScreen:
	if is_active():
		return current
	current = WorldLoadScreen.new()
	current.name = "WorldLoadScreen"
	parent.add_child(current)
	LoadReport.sink = current.report
	return current


static func is_active() -> bool:
	return current != null and is_instance_valid(current) and not current.is_queued_for_deletion()


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


## Schritt anzeigen und sofort zeichnen (auch mitten in einem blockierenden Aufbau).
func report(text: String, value: float) -> void:
	set_step(text, value)
	if is_inside_tree() and DisplayServer.get_name() != "headless":
		DisplayServer.process_events()
		RenderingServer.force_draw()


## Schritt anzeigen; der Balken läuft nie rückwärts.
func set_step(text: String, value: float) -> void:
	fraction = maxf(fraction, clampf(value, 0.0, 1.0))
	if steps.is_empty() or steps[steps.size() - 1] != text:
		steps.append(text)
		step_ms.append(Time.get_ticks_msec())
	_step.text = text
	_percent.text = "%d %%" % roundi(fraction * 100.0)
	_bar.value = fraction * 100.0


## Ausblenden und entfernen.
func finish() -> void:
	set_step("Bereit", 1.0)
	LoadReport.sink = Callable()
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, FADE_TIME)
	await tween.finished
	current = null
	queue_free()


func _exit_tree() -> void:
	if current == self:
		current = null
		LoadReport.sink = Callable()


## Tasten und Gamepad gehören während des Ladens nicht der Welt.
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _build() -> void:
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UiTheme.build()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var back := ColorRect.new()
	back.color = NeonPalette.NIGHT_SKY
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	center.add_child(column)
	column.add_child(_title())
	_bar.custom_minimum_size = BAR_SIZE
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override(
		"fill", UiTheme.box(NeonPalette.UI_ACCENT, NeonPalette.UI_ACCENT, 1.0)
	)
	_bar.add_theme_stylebox_override(
		"background", UiTheme.box(NeonPalette.FOG, NeonPalette.AMBIENT, 1.0)
	)
	column.add_child(_bar)
	var row := HBoxContainer.new()
	column.add_child(row)
	_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	row.add_child(_step)
	_percent.add_theme_font_override("font", UiFonts.mono())
	_percent.add_theme_color_override("font_color", NeonPalette.UI_ACCENT)
	row.add_child(_percent)
	set_step("Karte wird geöffnet", 0.0)


func _title() -> Label:
	var title := Label.new()
	title.text = "NEONTAL"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UiFonts.title())
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", NeonPalette.NEON_PINK)
	title.add_theme_color_override("font_outline_color", NeonPalette.NEON_CYAN)
	title.add_theme_constant_override("outline_size", 2)
	return title
