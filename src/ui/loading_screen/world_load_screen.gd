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
## How fast the shown bar follows the target (exponential damping per second).
const FOLLOW := 8.0
## Smooth glide to 100 % before fading out.
const FINISH_GLIDE := 0.2
## Micro-steps used to visibly glide across jumps during blocking build steps.
const GLIDE_STEPS := 5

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
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		_show(_target)
		return
	var start := shown
	var gap := _target - start
	if gap > 0.02:
		for i: int in range(1, GLIDE_STEPS + 1):
			var u := float(i) / float(GLIDE_STEPS)
			var eased := 1.0 - pow(1.0 - u, 3.0)
			_show(start + gap * eased)
			DisplayServer.process_events()
			RenderingServer.force_draw()
	else:
		_show(_target)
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
	if not is_inside_tree():
		_show(_target)


func _process(delta: float) -> void:
	_target = maxf(_target, _timeline.expected(fraction))
	if shown < _target:
		var alpha := 1.0 - exp(-delta * FOLLOW)
		_show(minf(_target, shown + (_target - shown) * alpha + delta * 0.01))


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
	if shown < 0.999 and DisplayServer.get_name() != "headless":
		var glide := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		glide.tween_method(_show, shown, 1.0, FINISH_GLIDE)
		await glide.finished
	else:
		_show(1.0)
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
	NeonMenuStyle.style_progress_bar(_bar, BAR_SIZE.y)
	column.add_child(_bar)
	var row := HBoxContainer.new()
	column.add_child(row)
	_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	row.add_child(_step)
	_percent.add_theme_font_override("font", UiFonts.sans())
	_percent.add_theme_color_override("font_color", NeonMenuStyle.heading_color)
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
