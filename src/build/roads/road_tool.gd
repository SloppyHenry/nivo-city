class_name RoadTool
extends RefCounted
## Build mode road tools: straight (chained), curve (start, direction, end; the next
## curve joins tangentially), grid (drag a rectangle), rebuild (change type), demolish,
## move ([RoadMover]).
## [BuildMode] passes pointer movement, clicks and cancel in; preview, label and,
## on click, the change through [RoadEditor] happen here.

enum Mode { STRAIGHT, CURVE, GRID, REBUILD, DEMOLISH, MOVE }

## The preview was computed (duration in ms, for measurements).
signal previewed(ms: float)
## A change was made.
signal committed(result: Dictionary)

var mode := Mode.STRAIGHT
var cls_name := "GRID"
var grid_spacing := 48.0
var editor: RoadEditor
var preview: RoadPreview
var label: RoadLabel
var houses: Array[GlbPlacement] = []
var kit: Array[GlbPlacement] = []
var hider: BuildingHider
## Evaluation of the last preview ({"valid", "lines", "info", "found"}), empty without a preview.
var current := {}
var last_preview_ms := 0.0
var mover := RoadMover.new()

var _anchor: Variant = null
var _control: Variant = null
var _tangent: Variant = null
var _snap := {}
var _index: Array = []
var _index_edits := -1
var _hide_log := {}


func _init() -> void:
	mover.tool = self


func set_mode(m: Mode) -> void:
	mode = m
	cancel()


func set_class(c: String) -> void:
	cls_name = c
	_refresh()


## Cancels the running input (right click, Esc, tool change).
func cancel() -> void:
	_anchor = null
	_control = null
	_tangent = null
	current = {}
	mover.reset()
	if preview != null:
		preview.clear()
	if label != null:
		label.visible = false


func is_drawing() -> bool:
	return _anchor != null or mover.is_active()


## Pointer moved: [world] (xz), [shift] holds 15° angles, [height] is the camera height, [screen] the
## window position for the label.
func motion(world: Vector2, shift: bool, height: float, screen: Vector2) -> void:
	if _index_edits != editor.edits:
		_index = RoadSnap.build_index(editor.map)
		_index_edits = editor.edits
	var radius := RoadSnap.radius_for(height)
	if mode == Mode.MOVE:
		mover.motion(world, radius, screen)
		return
	_snap = RoadSnap.snap(editor.map, _index, world, _anchor, shift, radius)
	_screen = screen
	_refresh()


var _screen := Vector2.ZERO


## Left click at the snapped point. Returns true if something happened.
func press() -> bool:
	if mode == Mode.MOVE:
		return mover.press()
	if _snap.is_empty():
		return false
	var pos: Vector2 = _snap["pos"]
	match mode:
		Mode.REBUILD, Mode.DEMOLISH:
			return _hit_segment(pos)
		Mode.CURVE:
			return _press_curve(pos)
		_:
			return _press_line(pos)


func _press_line(pos: Vector2) -> bool:
	if _anchor == null:
		_anchor = pos
		return true
	var ok := _commit(current)
	if ok:
		_anchor = pos if mode == Mode.STRAIGHT else null
	return ok


func _press_curve(pos: Vector2) -> bool:
	if _anchor == null:
		_anchor = pos
		_control = null
		return true
	if _control == null and _tangent == null:
		_control = pos
		return true
	var ok := _commit(current)
	if ok:
		var line: PackedVector2Array = current["lines"][0]["line"]
		_tangent = RoadCurve.end_direction(line)
		_anchor = pos
		_control = null
	return ok


func _hit_segment(pos: Vector2) -> bool:
	var hit := RoadEdit.nearest_segment(editor.map, pos, 3.0)
	if hit.is_empty():
		return false
	var id := int(hit["seg"]["id"])
	var res: Dictionary
	if mode == Mode.DEMOLISH:
		res = editor.apply(
			"Straße abreißen", func() -> Dictionary: return RoadEdit.remove_segment(editor.map, id)
		)
	else:
		var name := cls_name
		res = editor.apply(
			"Straßentyp", func() -> Dictionary: return RoadEdit.set_class(editor.map, id, name)
		)
	if not res.is_empty():
		committed.emit(res)
	return not res.is_empty()


## Candidate lines for the current state.
func _candidate_lines() -> Array:
	if _snap.is_empty():
		return []
	var pos: Vector2 = _snap["pos"]
	if mode == Mode.REBUILD or mode == Mode.DEMOLISH:
		return _segment_lines(pos)
	if _anchor == null:
		return []
	var a: Vector2 = _anchor
	match mode:
		Mode.GRID:
			return RoadCandidates.grid_lines(a, pos, grid_spacing, cls_name)
		Mode.CURVE:
			return _curve_lines(a, pos)
	return [{"line": PackedVector2Array([a, pos]), "cls": cls_name}]


func _curve_lines(a: Vector2, pos: Vector2) -> Array:
	var c: Vector2
	if _control != null:
		c = _control
	elif _tangent != null:
		c = RoadCurve.control_from_tangent(a, _tangent, pos)
	else:
		return [{"line": PackedVector2Array([a, pos]), "cls": cls_name}]
	return [{"line": RoadCurve.bezier(a, c, pos), "cls": cls_name}]


func _segment_lines(pos: Vector2) -> Array:
	var hit := RoadEdit.nearest_segment(editor.map, pos, 3.0)
	if hit.is_empty():
		return []
	var seg: Dictionary = hit["seg"]
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(editor.map))
	return [{"line": line, "cls": cls_name if mode == Mode.REBUILD else str(seg["class"])}]


func _refresh() -> void:
	var t0 := Time.get_ticks_usec()
	var guides := _guide_segments()
	var lines := _candidate_lines()
	if lines.is_empty():
		current = {}
		preview.clear()
		preview.show_guides(guides)
		label.visible = false
		return
	current = RoadCandidates.evaluate(editor.map, lines, houses, kit, hidden_skip())
	var demolish := mode == Mode.DEMOLISH
	preview.show_lines(
		current["lines"], current["valid"] and not demolish, editor.ground, current["found"]
	)
	preview.show_guides(guides)
	var info: Dictionary = current["info"]
	if _anchor != null and _snap.has("pos"):
		var v: Vector2 = (_snap["pos"] as Vector2) - (_anchor as Vector2)
		if v.length() >= 0.5:
			info["angle_deg"] = fposmod(rad_to_deg(v.angle()), 360.0)
	label.show_at(_screen, RoadLabel.describe(info), current["valid"])
	last_preview_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	previewed.emit(last_preview_ms)


func _guide_segments() -> Array:
	var out: Array = []
	if _snap.has("guide_from") and _snap.has("pos"):
		out.append([_snap["guide_from"], _snap["pos"]])
	if mode == Mode.CURVE and _anchor != null and _control != null and _snap.has("pos"):
		out.append([_anchor, _control])
		out.append([_control, _snap["pos"]])
	return out


## Houses and things already hidden (no longer obstacles).
func hidden_skip() -> Dictionary:
	var skip := {}
	for p: GlbPlacement in hider.hidden_list():
		skip[p] = true
	return skip


## Carries out evaluation [ev]: obstacles make way (map and scene), lines are inserted.
func _commit(ev: Dictionary) -> bool:
	if ev.is_empty() or not ev["valid"]:
		return false
	var found: Dictionary = ev["found"]
	var lines: Array = ev["lines"]
	var map := editor.map
	return run(
		"Straße" if lines.size() == 1 else "Raster",
		found,
		func() -> Dictionary: return _build(map, lines, found)
	)


## Runs change [op] with a history entry; the obstacles [found] make way in the scene.
func run(title: String, found: Dictionary, op: Callable) -> bool:
	var map := editor.map
	var manual := {}
	for p: GlbPlacement in found["houses"]:
		manual[p] = (
			RoadBlockers._placed_index(map, Vector2(p.transform.origin.x, p.transform.origin.z))
			>= 0
		)
	var res := editor.apply(title, op)
	if res.is_empty():
		return false
	_hide_scene(found, map, manual)
	committed.emit(res)
	return true


func _build(map: MapData, lines: Array, found: Dictionary) -> Dictionary:
	var merged := {"lines": [], "spots": [], "add": []}
	for d: Dictionary in lines:
		var r := RoadEdit.add_polyline(map, d["line"], d["cls"], d.get("ys", PackedFloat32Array()))
		for k: String in merged:
			(merged[k] as Array).append_array(r.get(k, []))
	if (merged["lines"] as Array).is_empty():
		return {}
	RoadBlockers.remove_from_map(map, found)
	return merged


func _hide_scene(found: Dictionary, map: MapData, manual: Dictionary) -> void:
	for p: GlbPlacement in found["houses"]:
		_hide_log[p] = manual[p]
		hider.hide(p)
	for p: GlbPlacement in found["kit"]:
		hider.hide(p)
	sync_houses(map)


## Syncs the hidden houses with the map data (after undo/redo).
func sync_houses(map: MapData) -> void:
	var removed: Array[Vector2] = []
	for d: Dictionary in map.buildings_removed:
		removed.append(Vector2(float(d["x"]), float(d["z"])))
	for p: GlbPlacement in _hide_log:
		var o := Vector2(p.transform.origin.x, p.transform.origin.z)
		var want := false
		if _hide_log[p]:
			want = RoadBlockers._placed_index(map, o) < 0
		else:
			want = BuildingOverrides.is_removed(p.footprint, removed)
		if want and not hider.is_hidden(p):
			hider.hide(p)
		elif not want and hider.is_hidden(p):
			hider.show(p)
