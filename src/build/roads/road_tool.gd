class_name RoadTool
extends RefCounted
## Build mode road tools: straight (chained), curve ([RoadCurveTool]: start, corner, end or a
## tangent arc from a street end; the next curve joins tangentially), grid (drag a
## rectangle), rebuild (change type), move ([RoadMover]). Demolishing streets is part of the
## central demolish tool ([RoadDemolish]).
## [BuildMode] passes pointer movement, clicks and cancel in; preview, label and,
## on click, the change through [RoadEditor] happen here.

enum Mode { STRAIGHT, CURVE, GRID, REBUILD, MOVE }

## Forms that build at the height set with [RoadLift]; the others stay on the terrain.
const HEIGHT_MODES: Array[Mode] = [Mode.STRAIGHT, Mode.CURVE]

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
var curve := RoadCurveTool.new()
## Curve of the current preview ([method RoadCurveTool.design]).
var _designed := {}
var _snap := {}
var _index: Array = []
var _index_edits := -1
var _hide_log := {}
var _screen := Vector2.ZERO
## Height of the free end ([RoadLift], Page Up/Down).
var lift := RoadLift.new()


func _init() -> void:
	mover.tool = self


func set_mode(m: Mode) -> void:
	mode = m
	cancel()


func set_class(c: String) -> void:
	cls_name = c
	refresh()


## Cancels the running input (right click, Esc, tool change).
func cancel() -> void:
	_anchor = null
	curve.reset()
	_designed = {}
	current = {}
	mover.reset()
	if preview != null:
		preview.clear()
	if label != null:
		label.visible = false


## true while the next street runs below the terrain: the underground view shows it.
func goes_below() -> bool:
	return HEIGHT_MODES.has(mode) and lift.goes_below(current, is_drawing())


func is_drawing() -> bool:
	return _anchor != null or curve.anchor != null or mover.is_active()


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
	var from: Variant = curve.anchor if mode == Mode.CURVE else _anchor
	var lf := lift if HEIGHT_MODES.has(mode) else null
	_snap = RoadSnap.snap(editor.map, _index, world, from, shift, radius, lf)
	_screen = screen
	refresh()


## Left click at the snapped point. Returns true if something happened.
func press() -> bool:
	if mode == Mode.MOVE:
		return mover.press()
	if _snap.is_empty():
		return false
	var pos: Vector2 = _snap["pos"]
	lift.aim(pos)
	match mode:
		Mode.REBUILD:
			return _hit_segment(pos)
		Mode.CURVE:
			return _press_curve()
		_:
			return _press_line(pos)


func _press_line(pos: Vector2) -> bool:
	if _anchor == null:
		_anchor = pos
		lift.fix_start()
		refresh()
		return true
	if not _commit(current):
		return false
	_anchor = pos if mode == Mode.STRAIGHT else null
	lift.fix_start()
	return true


func _press_curve() -> bool:
	if curve.anchor == null:
		lift.fix_start()
	if not curve.press(editor.map, _snap):
		refresh()
		return true
	var d := _designed
	if not _commit(current, d):
		return false
	curve.chain(d)
	lift.fix_start()
	refresh()
	return true


func _hit_segment(pos: Vector2) -> bool:
	var hit := RoadEdit.nearest_segment(editor.map, pos, 3.0)
	if hit.is_empty():
		return false
	var id := int(hit["seg"]["id"])
	var res := editor.apply(
		"Straßentyp", func() -> Dictionary: return RoadEdit.set_class(editor.map, id, cls_name)
	)
	if not res.is_empty():
		committed.emit(res)
	return not res.is_empty()


## Candidate lines for the current state.
func _candidate_lines() -> Array:
	if _snap.is_empty():
		return []
	var pos: Vector2 = _snap["pos"]
	if mode == Mode.REBUILD:
		return _segment_lines(pos)
	if mode == Mode.CURVE:
		_designed = curve.design(pos, cls_name)
		return [] if _designed.is_empty() else [_designed]
	if _anchor == null:
		return []
	var a: Vector2 = _anchor
	match mode:
		Mode.GRID:
			return RoadCandidates.grid_lines(a, pos, grid_spacing, cls_name)
	return [{"line": PackedVector2Array([a, pos]), "cls": cls_name}]


func _segment_lines(pos: Vector2) -> Array:
	var hit := RoadEdit.nearest_segment(editor.map, pos, 3.0)
	if hit.is_empty():
		return []
	var seg: Dictionary = hit["seg"]
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(editor.map))
	return [{"line": line, "cls": cls_name}]


func refresh() -> void:
	var t0 := Time.get_ticks_usec()
	var lines := _candidate_lines()
	preview.ground = editor.ground
	preview.show_marker(_snap.get("pos"), str(_snap.get("kind", "")))
	if lines.is_empty():
		current = {}
		preview.clear_lines()
		preview.show_guides(_guide_segments())
		label.visible = false
		return
	var lf := lift if HEIGHT_MODES.has(mode) else null
	current = RoadCandidates.evaluate(editor.map, lines, houses, kit, hidden_skip(), lf)
	if mode == Mode.CURVE:
		_curve_info(current)
	preview.show_lines(current["lines"], current["valid"], editor.ground, current["found"])
	preview.show_guides(_guide_segments())
	var info: Dictionary = current["info"]
	if _anchor != null and _snap.has("pos"):
		var v: Vector2 = (_snap["pos"] as Vector2) - (_anchor as Vector2)
		if v.length() >= 0.5:
			info["angle_deg"] = fposmod(rad_to_deg(v.angle()), 360.0)
	info["snap"] = str(_snap.get("kind", ""))
	label.show_at(_screen, RoadLabel.describe(info), current["valid"])
	last_preview_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	previewed.emit(last_preview_ms)


func _guide_segments() -> Array:
	var out: Array = []
	if _snap.has("guide_from") and _snap.has("pos"):
		out.append([_snap["guide_from"], _snap["pos"]])
	if mode == Mode.CURVE and _snap.has("pos"):
		out.append_array(curve.guides(_snap["pos"]))
	return out


## Exact radius of the designed curve and its minimum radius as a hard limit.
func _curve_info(ev: Dictionary) -> void:
	var info: Dictionary = ev["info"]
	if _designed.has("radius"):
		info["radius"] = _designed["radius"]
	var why := str(_designed.get("reason", ""))
	if not why.is_empty() and str(info["reason"]).is_empty():
		info["reason"] = why
		ev["valid"] = false


## Houses and things already hidden (no longer obstacles).
func hidden_skip() -> Dictionary:
	var skip := {}
	for p: GlbPlacement in hider.hidden_list():
		skip[p] = true
	return skip


## Carries out evaluation [ev]: obstacles make way (map and scene), lines are inserted.
## [param curve_d]: designed curve whose alignment the new segment keeps.
func _commit(ev: Dictionary, curve_d := {}) -> bool:
	if ev.is_empty() or not ev["valid"]:
		return false
	var found: Dictionary = ev["found"]
	var lines: Array = ev["lines"]
	var map := editor.map
	var op := func() -> Dictionary:
		var before := RoadCurveTool.ids(map)
		var res := RoadLift.build(map, lines, found, lift.level)
		RoadCurveTool.keep_alignment(map, before, curve_d)
		return res
	return run("Straße" if lines.size() == 1 else "Raster", found, op)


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
