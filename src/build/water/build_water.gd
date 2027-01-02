class_name BuildWater
extends RefCounted
## Water tool of the map editor: "Fluss" (click points like a road; Enter, right click or
## "Fertig" finishes, Backspace or "Zurück" takes the last point back), "See" (click
## into a depression, it fills up to the chosen level above the clicked ground) and
## structures ([WorksTool]: shore wall, quay, harbour basin, dam, waterfall, ladder on a wall).
## Kinds also on Shift+1–8; removing is part of the demolish tool ([BuildDemolish]). The bodies live in the
## terrain ([member HeightField.waters]); every change is one undo step of the terrain.

enum Mode { FLUSS, SEE, MAUER, KAI, BECKEN, STAUMAUER, WASSERFALL, LEITER }
const NAMES: Array[String] = [
	"Fluss", "See", "Ufermauer", "Kai", "Hafenbecken", "Staumauer", "Wasserfall", "Leiter"
]

var bar := WaterBar.new()
var view := WaterView.new()
var preview := WaterPreview.new()
var active := false
var mode: Mode = Mode.FLUSS
var width := 14.0
var depth := 2.0
## Lake level above the clicked ground in m.
var rise := 4.0
## Values of the bar ([method WaterBar.values]).
var vals := {}
## Clicked points of the river or structure being drawn.
var points := PackedVector2Array()
## Duration of the last change (river or lake computed and stored) in ms.
var last_ms := 0.0

var _m: BuildMode
var _pos := Vector2.ZERO


func setup(m: BuildMode) -> void:
	_m = m
	view.field = m.terrain.field
	var scene := m.terrain.view.get_parent()
	scene.add_child(view)
	scene.add_child(preview)
	m.dock.set_tool_bar(&"water", bar)
	m.dock.tool_selected.connect(func(id: StringName) -> void: set_active(id == &"water"))
	bar.changed.connect(_configure)
	bar.finish_pressed.connect(finish)
	bar.back_pressed.connect(func() -> void: act(&"back", 0))


func set_active(on: bool) -> void:
	if _m == null:
		return
	active = on
	bar.visible = on
	if not on:
		_cancel()
	else:
		bar.emit_now()


func _configure(new_mode: int, new_vals: Dictionary) -> void:
	if new_mode != mode:
		_cancel()
	mode = new_mode as Mode
	vals = new_vals
	width = float(vals["breite"])
	depth = float(vals["tiefe"])
	rise = float(vals["pegel"])
	_update_preview()


func input(event: InputEvent) -> bool:
	if not active:
		return false
	var mm := event as InputEventMouseMotion
	if mm != null:
		_motion(mm.position)
		return false
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_click()
		return true
	return false


## Tool actions of [ToolKeys].
func act(name: StringName, arg: int) -> bool:
	match name:
		&"mode":
			return bar.pick(arg)
		&"size":
			return bar.nudge(arg)
	if points.is_empty():
		return false
	match name:
		&"finish":
			finish()
		&"back":
			points.resize(points.size() - 1)
			_update_preview()
		&"cancel":
			_cancel()
		_:
			return false
	return true


func _motion(screen: Vector2) -> void:
	var hit: Variant = _m.pointer.last_hit
	if hit == null:
		return
	var sv := _m.pointer.sv
	var k := Vector2(sv.size) / sv.get_tree().root.get_visible_rect().size
	_pos = TerrainBrush.on_surface(field(), _m.cam, screen * k, hit as Vector2)
	_update_preview()


func field() -> HeightField:
	return _m.terrain.field


## Click at the current pointer position (also used by tests with [param at]).
func _click() -> void:
	match mode:
		Mode.SEE:
			place_lake(_pos)
		Mode.WASSERFALL:
			WorksTool.fall_at(self, _pos)
		Mode.LEITER:
			WorksTool.ladder_at(self, _pos)
		_:
			points.append(_pos)
			_update_preview()
			if mode == Mode.STAUMAUER and points.size() == 2:
				finish()


## Finishes the line being drawn: a river or a structure.
func finish() -> bool:
	if mode == Mode.FLUSS:
		return finish_river()
	return WorksTool.finish(self)


## Finishes the river being drawn; false if it has too few points or no library.
func finish_river() -> bool:
	if points.size() < 2 or _m.terrain.is_busy():
		return false
	var t0 := Time.get_ticks_usec()
	var r := WaterBed.river(field(), points, width, depth)
	if r.is_empty():
		bar.set_status("Fluss: Rechenkern fehlt")
		return false
	var before := begin()
	field().waters.add_river(r)
	commit("Fluss", before, field().waters.river_box(field().waters.rivers.size() - 1))
	points.clear()
	_update_preview()
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	bar.set_status(
		"Fluss: %d Punkte, %.0f m Gefälle" % [r.size() / WaterSet.STRIDE, r[4] - r[r.size() - 1]]
	)
	return true


## Lake at [param p]: fills the depression up to [member rise] above the ground there.
func place_lake(p: Vector2) -> bool:
	if _m.terrain.is_busy():
		return false
	var t0 := Time.get_ticks_usec()
	var f := field()
	var fill := WaterBed.lake(f, p, f.height_at(p.x, p.y) + rise)
	var cells: PackedInt32Array = fill["zellen"]
	if cells.is_empty():
		bar.set_status("See: hier ist keine Mulde")
		return false
	var before := begin()
	f.waters.add_lake(f, p, float(fill["pegel"]), cells)
	commit("See", before, f.waters.lakes[f.waters.lakes.size() - 1]["box"] as Rect2)
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	bar.set_status("See: %d Zellen, Pegel %.1f m" % [cells.size(), float(fill["pegel"])])
	return true


## Removes the structure, lake or river within [param reach] m of [param p].
func remove_at(p: Vector2, reach: float) -> bool:
	if _m.terrain.is_busy():
		return false
	var before := begin()
	var area := Rect2(p, Vector2.ZERO).grow(reach)
	for w: Dictionary in field().waters.works.list:
		if (w["box"] as Rect2).has_point(p):
			area = area.merge(w["box"] as Rect2)
	for i: int in field().waters.rivers.size():
		if field().waters.river_box(i).has_point(p):
			area = area.merge(field().waters.river_box(i))
	for l: Dictionary in field().waters.lakes:
		if (l["box"] as Rect2).has_point(p):
			area = area.merge(l["box"] as Rect2)
	if not field().waters.remove_near(field(), p, reach):
		return false
	commit("Gewässer entfernen", before, area)
	return true


## State before a change (for the undo step).
func begin() -> Dictionary:
	_m.terrain.flush()
	return MapState.capture(_m.map)


## Stores the change as one undo step and remeshes [param area].
func commit(label: String, before: Dictionary, area: Rect2) -> void:
	_m.map.terrain = TerrainCodec.encode(field())
	_m.terrain.mark_synced()
	_m.history.record(label, before, MapState.capture(_m.map))
	_m.terrain.view.refresh(field().tiles_in(area))
	view.sync()


func _cancel() -> void:
	points.clear()
	_update_preview()


func _update_preview() -> void:
	var line := points.duplicate()
	if active and not points.is_empty():
		line.append(_pos)
	preview.show_river(field(), line, width if mode == Mode.FLUSS else 0.0)
	preview.show_line(
		field(), line if mode != Mode.FLUSS else PackedVector2Array(), mode == Mode.BECKEN
	)
	preview.show_cursor(field(), _pos, active, mode == Mode.SEE, rise)
