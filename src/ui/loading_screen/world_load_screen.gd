class_name WorldLoadScreen
extends CanvasLayer
## Loading screen before every way into the world: title, named step, progress bar.
## Sits above everything, takes all input and keeps drawing even during blocking
## build steps ([LoadReport]). [WorldLoader] drives the sequence.

const LAYER := 99
const FADE_TIME := 0.35
const BAR_SIZE := Vector2(320.0, 6.0)
const LOGO := "res://assets/logo/nivo_logo_660.png"
const LOGO_HEIGHT := 96.0
## How fast the shown bar follows the target (per second, fraction of the gap).
const FOLLOW := 6.0

## Der offene Ladebildschirm; null = keiner.
static var current: WorldLoadScreen = null

## Fraction 0..1 reported last by the loaders (never goes backward).
var fraction := 0.0
## Fraction of the expected loading time, what the bar shows (see [LoadTimeline]).
var shown := 0.0
## true once the world is complete (then the session may switch to playing).
var world_ready := false
## All shown step names in order (measurement and tests).
var steps: PackedStringArray = []
## Start of each step in ms since program start (measurement).
var step_ms: PackedInt64Array = []

var _root := Control.new()
var _step := Label.new()
var _percent := Label.new()
var _bar := ProgressBar.new()
var _timeline := LoadTimeline.load_saved()
var _target := 0.0


## Opens the screen under [param parent] (or returns the one already open).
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


## Shows a step and draws immediately (even in the middle of a blocking build).
func report(text: String, value: float) -> void:
	set_step(text, value)
	_show(_target)  # no frame runs in between: show the target directly
	if is_inside_tree() and DisplayServer.get_name() != "headless":
		DisplayServer.process_events()
		RenderingServer.force_draw()


## Shows a step; the bar never runs backward.
func set_step(text: String, value: float) -> void:
	fraction = maxf(fraction, clampf(value, 0.0, 1.0))
	_timeline.mark(fraction)
	_target = maxf(_target, _timeline.to_time(fraction))
	if steps.is_empty() or steps[steps.size() - 1] != text:
		steps.append(text)
		step_ms.append(Time.get_ticks_msec())
	_step.text = text
	# Blocking steps draw only here: jump straight to the target then.
	if value >= 1.0 or not is_inside_tree():
		_show(_target)


func _process(delta: float) -> void:
	_target = maxf(_target, _timeline.expected(fraction))
	if shown < _target:
		_show(minf(_target, shown + (_target - shown) * minf(1.0, delta * FOLLOW) + delta * 0.01))


func _show(value: float) -> void:
	shown = value
	_percent.text = "%d %%" % roundi(shown * 100.0)
	_bar.value = shown * 100.0


## Fades out and removes it.
func finish() -> void:
	set_step("Bereit", 1.0)
	# Only a full load (with houses) calibrates the bar for the next start.
	if steps.has("Häuser aufstellen"):
		_timeline.save()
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


## Keys and gamepad don't belong to the world while loading.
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
		"fill", NeonMenuStyle.box(NeonMenuStyle.accent, NeonMenuStyle.rim, 3, 4.0, 0.0, 0.0)
	)
	_bar.add_theme_stylebox_override(
		"background",
		NeonMenuStyle.box(
			Color(NeonPalette.FOG, 0.85), Color(NeonPalette.NEON_VIOLET, 0.45), 3, 0.0, 0.0, 0.0
		)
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


## Game logo as in the main menu.
func _title() -> Control:
	var logo := TextureRect.new()
	logo.texture = load(LOGO) as Texture2D
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(BAR_SIZE.x, LOGO_HEIGHT)
	return logo
