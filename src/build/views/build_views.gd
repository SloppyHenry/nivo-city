class_name BuildViews
extends RefCounted
## Views of the map editor over terrain and streets ([ViewCatalog]): one at a time or none,
## chosen in the "Ansicht" menu of the top bar, with V / Shift+V, or on the gamepad through
## Start → "Karte" → "Ansicht …". The map stays editable below; after a terrain edit only
## the changed cells are recomputed (the flow view as a whole: water runs anywhere downhill).

## Shortest time between two recomputations while painting, in ms.
const REFRESH_MS := 80
## A flow pass slower than this (ms, large maps) waits until the brush rests for
## [constant SETTLE_MS] instead of following every brush step.
const FLOW_LIVE_MS := 50.0
const SETTLE_MS := 300
## Seconds between checks of streets and blocks for the street and quarter views.
const POLL_S := 0.4

var view: int = ViewCatalog.View.AUS
var layer := ViewsLayer.new()
var panel := ViewsPanel.new()
var probe := TrafficProbe.new()
var flow_job := FlowJob.new()
## Time to switch a view on, in ms, per view.
var enable_ms := {}
## Cells recomputed by the last terrain refresh (size 0 = whole view).
var last_patch := Rect2i()

var _m: BuildMode
var _field: HeightField
var _old := PackedFloat32Array()
var _dirty := false
var _done_at := 0
var _changed_at := 0
## Duration of the last flow pass in ms.
var flow_ms := 0.0
var _poll := 0.0
var _seen: Array = []


func setup(m: BuildMode) -> void:
	_m = m
	layer.name = "Ansichten"
	layer.ground = m.visuals.overlay
	m.terrain.view.get_parent().add_child(layer)
	layer.tick.connect(_tick)
	layer.tree_exiting.connect(shutdown)
	panel.build(m.dock)
	panel.chosen.connect(set_view)
	panel.cancel_pressed.connect(cancel)
	m.dock.views_pressed.connect(func() -> void: panel.open.call_deferred(view))
	m.terrain.heights_changed.connect(_on_heights)
	panel.show_view(view)


## Next (or with [param step] -1 previous) view; "Aus" is part of the round.
func cycle(step: int = 1) -> void:
	set_view(posmod(view + step, ViewCatalog.NAMES.size()))


func set_view(v: int) -> void:
	if _m == null:
		return
	var t0 := Time.get_ticks_usec()
	shutdown()
	layer.clear_labels()
	layer.set_lines(null)
	view = v
	panel.show_view(v)
	layer.set_mode(ViewCatalog.MODES[v])
	_seen = []
	_fill()
	enable_ms[v] = float(Time.get_ticks_usec() - t0) / 1000.0


## Esc stops a running traffic run, V / Shift+V switch the view; true if handled.
func key(event: InputEventKey) -> bool:
	if _m == null or not event.pressed or event.echo:
		return false
	if event.physical_keycode == KEY_ESCAPE and probe.running():
		cancel()
		return true
	if event.physical_keycode != KEY_V or event.ctrl_pressed or event.meta_pressed:
		return false
	cycle(-1 if event.shift_pressed else 1)
	return true


func cancel() -> void:
	probe.cancel()


## Whole view from the current state.
func _fill() -> void:
	_field = _m.terrain.field
	_old = PackedFloat32Array() if _field == null else _field.heights.duplicate()
	_dirty = false
	last_patch = Rect2i()
	layer.sync_ground()
	match view:
		ViewCatalog.View.HOEHEN:
			if _field != null:
				ViewBuild.contours(layer, _field)
		ViewCatalog.View.STEIGUNG:
			if _field != null:
				ViewBuild.slope(layer, _field)
			_street_grades()
		ViewCatalog.View.WASSER:
			if _field != null and not _flow():
				panel.set_progress(-1.0, "Abfluss braucht die Rust-Erweiterung")
		ViewCatalog.View.VIERTEL:
			_quarters()
		ViewCatalog.View.VERKEHR:
			probe.start(_m.roads.editor.plan)
			panel.set_progress(0.0, "Probelauf %d min …" % int(TrafficProbe.SIM_SECONDS / 60.0))


func _on_heights() -> void:
	_dirty = true
	_changed_at = Time.get_ticks_msec()


## Time for the next terrain refresh (slow flow passes only once the brush rests).
func _due() -> bool:
	var now := Time.get_ticks_msec()
	if view == ViewCatalog.View.WASSER and flow_ms > FLOW_LIVE_MS:
		return now - _changed_at >= SETTLE_MS
	return now - _done_at >= REFRESH_MS


## Flow pass: in the frame while it is fast, else in the background ([FlowJob]).
func _flow() -> bool:
	if flow_ms > FLOW_LIVE_MS and ViewRasters.native():
		var size := Vector2i(_field.cols, _field.rows)
		flow_job.start(_field.heights, size, ViewRasters.wet(_field))
		return true
	var t0 := Time.get_ticks_usec()
	var ok := ViewBuild.flow(layer, _field)
	flow_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return ok


func _flow_done() -> void:
	var data := flow_job.poll()
	if not data.is_empty() and _field != null:
		ViewBuild.show_flow(layer, _field, data)
		flow_ms = flow_job.ms


func _tick() -> void:
	if view == ViewCatalog.View.AUS:
		return
	layer.sync_ground()
	if _m.terrain.field != _field:
		_fill()
		return
	if _dirty and _due():
		_refresh()
	if view == ViewCatalog.View.WASSER:
		_flow_done()
	if view == ViewCatalog.View.VERKEHR:
		_traffic()
		return
	_poll -= layer.get_process_delta_time()
	if _poll <= 0.0:
		_poll = POLL_S
		_watch()


## Terrain changed: only the changed cells (contours, slope), the flow as a whole.
func _refresh() -> void:
	_dirty = false
	_done_at = Time.get_ticks_msec()
	if _field == null:
		return
	var r := ViewRasters.changed(_old, _field.heights, _field.cols)
	if r.size.x <= 0:
		return
	_old = _field.heights.duplicate()
	last_patch = r
	match view:
		ViewCatalog.View.HOEHEN:
			ViewBuild.water_mask(layer, _field)
			ViewBuild.contour_labels(layer, _field, r)
		ViewCatalog.View.STEIGUNG:
			ViewBuild.slope_patch(layer, _field, r)
			_seen = []  # street heights follow the terrain
		ViewCatalog.View.WASSER:
			_flow()
			last_patch = Rect2i(0, 0, _field.cols, _field.rows)


## Streets (slope view) and blocks (quarter view) changed since the last look?
func _watch() -> void:
	if view == ViewCatalog.View.STEIGUNG:
		var key := [_m.roads.editor.edits]
		if key != _seen:
			_street_grades()
	elif view == ViewCatalog.View.VIERTEL:
		var key := [_m.houses.blocks.blocks, _m.map.districts.hash(), _m.map.areas.size()]
		if _seen.is_empty() or not is_same(key[0], _seen[0]) or key[1] != _seen[1]:
			_quarters()


func _street_grades() -> void:
	_seen = [_m.roads.editor.edits]
	layer.set_lines(ViewLines.grades(_m.roads.editor.plan))


func _quarters() -> void:
	var blocks: Array = _m.houses.blocks.blocks
	_seen = [blocks, _m.map.districts.hash(), _m.map.areas.size()]
	var rect := _m.map.bounds.grow(64.0) if _field == null else _field.area()
	ViewBuild.quarters(layer, _m.map, blocks, rect, _field)


func _traffic() -> void:
	if probe.running():
		panel.set_progress(probe.progress, "Probelauf … %d %%" % roundi(probe.progress * 100.0))
	if not probe.poll():
		return
	if not probe.error.is_empty():
		panel.set_progress(-1.0, probe.error)
		return
	if probe.cancelled:
		panel.set_progress(-1.0, "Probelauf abgebrochen")
		return
	layer.set_lines(ViewLines.loads(probe.graph, probe.load))
	var note := (
		"%d Autos · %d min · %.1f s"
		% [probe.cars, int(TrafficProbe.SIM_SECONDS / 60.0), probe.ms / 1000.0]
	)
	panel.set_progress(-1.0, note.replace(".", ","))


func shutdown() -> void:
	probe.shutdown()
	flow_job.shutdown()
