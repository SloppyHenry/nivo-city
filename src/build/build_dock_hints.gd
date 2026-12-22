class_name BuildDockHints
extends RefCounted
## Status line of the map editor ([BuildDock]): name and hint of the active tool in its mode
## ([BuildHelp]), now and then replaced by a short message.

## Seconds a message (start tool, gamepad) replaces the tool's hint.
const MESSAGE_TIME := 3.0

## Mode of a tool: (tool_id) -> int; picks its hint in [BuildHelp].
var mode_source: Callable
var ttl := 0.0

var _dock: BuildDock
## Labels of [method BuildDockFrame.status_bar]; empty until the dock is built.
var _bar := {}


func setup(dock: BuildDock, bar: Dictionary) -> void:
	_dock = dock
	_bar = bar


func process(delta: float) -> void:
	if ttl > 0.0:
		ttl -= delta
		if ttl <= 0.0:
			show()


## Short message instead of the hint for a moment.
func message(text: String) -> void:
	if _bar.is_empty():
		return
	var lbl := _bar["hint"] as Label
	InputHint.attach(lbl, text, text)
	lbl.visible = true
	(_bar["hints"] as HintBar).visible = false
	(_bar["tool"] as Label).visible = false
	ttl = MESSAGE_TIME


## The mode of the active tool changed: new hint, unless a message is showing.
func refresh() -> void:
	if ttl <= 0.0 and not _bar.is_empty():
		show()


## Name of the tool and its hint, for the keyboard or the gamepad (no hover needed).
func show() -> void:
	ttl = 0.0
	var id := _dock.current_tool()
	var head := _dock.tool_name(id)
	var mode: int = mode_source.call(id) if mode_source.is_valid() else 0
	var keys := BuildHelp.text_of(id, mode)
	var pad := BuildHelp.pad_of(id)
	(_bar["tool"] as Label).text = head
	(_bar["tool"] as Label).visible = true
	var hb := _bar["hints"] as HintBar
	hb.set_text_hints(keys, pad)
	hb.visible = true
	var lbl := _bar["hint"] as Label
	InputHint.attach(lbl, head + " · " + keys, head + " · " + pad)
	lbl.visible = false


## Ground point and terrain height under the pointer (null = pointer off the map).
func set_pointer(spot: Variant, height: float) -> void:
	var l := _bar["spot"] as Label
	if spot == null:
		l.text = ""
		return
	var p: Vector2 = spot
	l.text = ("x %d · z %d · Höhe %.1f m" % [roundi(p.x), roundi(p.y), height]).replace(".", ",")


## Frame rate and draw calls; only shown after F3.
func set_debug(text: String) -> void:
	(_bar["debug"] as Label).text = text


func toggle_debug() -> void:
	var l := _bar["debug"] as Label
	l.visible = not l.visible
