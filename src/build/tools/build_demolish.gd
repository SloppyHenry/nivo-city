class_name BuildDemolish
extends RefCounted
## The one demolish tool of the map editor (rail "Abreißen", key X): removes whatever is under
## the pointer. "Alles" takes the first hit in the order of [constant FINDERS]; the other modes
## only look at one sort. Dragging removes more of the same sort (houses, plants) as one undo
## step. What is hit, and how it goes, comes from [DemolishTargets].

enum Mode { ALLES, GEBAEUDE, STRASSEN, GRUEN, WASSER, MARKEN, UBAHN }
const NAMES: Array[String] = ["Alles", "Gebäude", "Straßen", "Grün", "Wasser", "Marken", "U-Bahn"]
const TIPS: Array[String] = [
	"Was unter dem Zeiger liegt; freie Stelle im Block: Block leeren",
	"Nur Häuser; freie Stelle im Block: Block leeren",
	"Nur Straßen, Brücken und Tunnel",
	"Pflanzen, Möbel und Deko im Kreis; Größe mit +/−",
	"Flüsse, Seen und Bauwerke am Wasser",
	"Haltepunkte, Starts, Orte und Zonen",
	"Bahnhöfe und Strecken der U-Bahn",
]
## Finder names of [DemolishTargets] per mode, first hit wins.
const FINDERS: Array = [
	[&"house", &"stop", &"start", &"place", &"plant", &"street", &"water", &"outline", &"block"],
	[&"house", &"block"],
	[&"street"],
	[&"plants"],
	[&"water"],
	[&"stop", &"start", &"place", &"zone"],
	[&"metro"],
]

var active := false
var bar := HFlowContainer.new()
var modes := ToolModes.new(NAMES, TIPS)
var radius := ToolStepper.new("Radius", 3.0, 60.0, 1.0, 12.0, " m")
var targets := DemolishTargets.new()

var _m: BuildMode
var _pos: Variant = null
var _screen := Vector2.ZERO
## Sort of the running stroke; empty = none.
var _stroke: StringName = &""


func setup(m: BuildMode) -> void:
	_m = m
	targets.setup(m)
	bar.name = "AbrissLeiste"
	bar.visible = false
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_child(modes)
	bar.add_child(radius)
	radius.visible = false
	modes.picked.connect(_on_mode)
	radius.changed.connect(func(_v: float) -> void: _refresh())
	m.dock.set_tool_bar(&"demolish", bar)
	m.dock.tool_selected.connect(func(id: StringName) -> void: set_active(id == &"demolish"))


## Key X: takes the tool.
func choose() -> void:
	_m.dock.take_tool(&"demolish")


func set_active(on: bool) -> void:
	if active and not on:
		_end_stroke()
		_clear()
	active = on
	bar.visible = on
	_m.houses.keep_blocks = on
	_show_metro()


## Tool actions of [ToolKeys].
func act(name: StringName, arg: int) -> bool:
	match name:
		&"mode":
			if arg >= NAMES.size():
				return false
			modes.pick(arg)
			return true
		&"size":
			if modes.mode != Mode.GRUEN:
				return false
			radius.nudge(arg)
			return true
		&"cancel":
			return _end_stroke()
	return false


func input(event: InputEvent) -> bool:
	if not active:
		return false
	var mm := event as InputEventMouseMotion
	if mm != null:
		_pos = _m.pointer.last_hit
		_screen = mm.position
		if not _stroke.is_empty():
			_take(_stroke)
		_refresh()
		return false
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not mb.pressed:
		_end_stroke()
		return false
	_press()
	return true


func _on_mode(_mode: int) -> void:
	radius.visible = modes.mode == Mode.GRUEN
	_show_metro()
	_m.dock.hints.refresh()
	_m.dock.context.refit()
	_refresh()


func _show_metro() -> void:
	_m.input_handler.metro.show_for_others(active and modes.mode == Mode.UBAHN)


func _press() -> void:
	var t := _target()
	if t.is_empty():
		_m.dock.set_status("Hier ist nichts zum Abreißen")
		return
	if bool(t["drag"]):
		_stroke = t["sort"]
		_m.houses.actions.begin_group()
	(t["take"] as Callable).call()
	_pulse()
	_refresh()


## Removes more of [param sort] while dragging.
func _take(sort: StringName) -> void:
	var t := _target()
	if not t.is_empty() and t["sort"] == sort:
		(t["take"] as Callable).call()
		_pulse()


func _pulse() -> void:
	var juice := _m.houses.house.juice
	if juice != null and _pos != null:
		juice.pulse(_pos as Vector2, NeonPalette.NEON_PINK, 9.0, true)


func _end_stroke() -> bool:
	if _stroke.is_empty():
		return false
	_stroke = &""
	_m.houses.actions.end_group("Abreißen")
	return true


func _target() -> Dictionary:
	if _pos == null:
		return {}
	targets.radius = radius.value
	for finder: StringName in FINDERS[modes.mode]:
		var t := targets.find(finder, _pos as Vector2)
		if not t.is_empty():
			return t
	return {}


func _refresh() -> void:
	if not active:
		return
	var t := _target()
	if t.is_empty():
		_clear()
		return
	_m.houses.preview.hide_ghost()
	(t["draw"] as Callable).call()
	_m.houses.label.show_at(_screen, str(t["text"]), true)


func _clear() -> void:
	_m.houses.preview.clear()
	_m.houses.label.visible = false
