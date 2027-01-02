class_name StopTool
extends RefCounted
## Stops tool: marks taxi stands and bus stops on a street side ([member MapData.stops]).
## A click beside a street sets a stop of the chosen [member kind] on that kerb; the demolish
## tool ([BuildDemolish]) removes them. Glowing posts show the stops while building, a ghost
## follows the mouse.

signal message(text: String)

## Clicks further from a street are ignored, this close to a stop there is no room for another (m).
const MAX_DIST := 30.0
const NEAR_M := 8.0
## The posts stand this far beside the roadway line, towards the kerb of the stop (m).
const SIDE_M := 4.0
const COLORS := {"taxi": NeonPalette.NEON_YELLOW, "bus": NeonPalette.NEON_CYAN}
## A subway entrance this near to a stop (along the street, from the roadway line) is in its way (m).
const STAIRS_NEAR := Vector2(13.0, 20.0)
const NAMES := {"taxi": "Taxistand", "bus": "Bushaltestelle"}

var active := false
var kind := "taxi"
var map: MapData
var cam: BuildCamera

var _sv: SubViewport
var _history: BuildHistory
var _root := Node3D.new()
var _ghost: Node3D
var _build_visible := true


func setup(
	p_map: MapData, p_scene: Node3D, p_cam: BuildCamera, p_sv: SubViewport, p_history: BuildHistory
) -> void:
	map = p_map
	cam = p_cam
	_sv = p_sv
	_history = p_history
	_root.name = "Haltepunkte"
	p_scene.add_child(_root)
	_ghost = _post(NeonPalette.NEON_CYAN, 0.35)
	_ghost.name = "HaltepunktGeist"
	p_scene.add_child(_ghost)
	_ghost.visible = false
	refresh()


func set_active(on: bool) -> void:
	active = on
	_ghost.visible = false
	refresh()


## Shows the posts while building, hides them while playing.
func set_build_visible(on: bool) -> void:
	_build_visible = on
	_root.visible = on
	_ghost.visible = _ghost.visible and on


## Undo/redo: takes the stops from a history state.
func restore(state: Dictionary) -> void:
	if state.has("stops") and map != null:
		map.stops.assign((state["stops"] as Array).duplicate(true))
	refresh()


## The ghost follows the street side under the pointer.
func motion(event: InputEventMouseMotion) -> void:
	if not active or cam == null or _sv == null:
		return
	var stop := _stop_at(_ground(event.position))
	_ghost.visible = _build_visible and not stop.is_empty()
	if not stop.is_empty():
		_ghost.position = _post_spot(stop)
		_tint(_ghost, COLORS[kind] as Color, 0.4)


## Left click sets a stop.
func input(event: InputEvent) -> bool:
	if not active or map == null or cam == null or _sv == null:
		return false
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return false
	var click: Variant = _ground(mb.position)
	if click == null:
		return true
	if marked_near(click as Vector2) >= 0:
		message.emit("Hier steht schon ein Haltepunkt · X: abreißen")
		return true
	var before := MapState.capture(map)
	var stop := _stop_at(click)
	if stop.is_empty():
		message.emit("%s nur an Straßen" % NAMES[kind])
		return true
	map.stops.append(stop)
	_record("%s setzen" % NAMES[kind], before)
	var hint := " · U-Bahn-Eingang im Weg, besser woanders" if stairs_near(map, stop) else ""
	message.emit("%s gesetzt%s" % [NAMES[kind], hint])
	return true


## Does a subway entrance of [param on] lie at the kerb of [param stop]?
static func stairs_near(on: MapData, stop: Dictionary) -> bool:
	var layout := MetroLayout.of(on)
	if layout == null:
		return false
	var d := StreetStops.direction(stop)
	var at := Vector2(float(stop["x"]), float(stop["z"]))
	return layout.shafts.any(
		func(s: MetroLayout.Shaft) -> bool:
			var way := Vector2(s.xf.origin.x, s.xf.origin.z) - at
			var side := way.dot(Vector2(-d.y, d.x))
			return (
				s.used and absf(way.dot(d)) < STAIRS_NEAR.x and side > 0.0 and side < STAIRS_NEAR.y
			)
	)


## Rebuilds the posts from [member MapData.stops].
func refresh() -> void:
	for c: Node in _root.get_children():
		c.queue_free()
	if map == null:
		return
	for stop: Dictionary in map.stops:
		var post := _post(COLORS.get(str(stop.get("art", "")), NeonPalette.UI_TEXT) as Color, 1.0)
		post.position = _post_spot(stop)
		_root.add_child(post)


## The stop that a click at [param click] would set; empty away from streets.
func _stop_at(click: Variant) -> Dictionary:
	if click == null or map == null:
		return {}
	var s := MapGeometry.nearest_street(map, click as Vector2)
	if s.is_empty() or (s["pos"] as Vector2).distance_to(click as Vector2) > MAX_DIST:
		return {}
	return StreetStops.make(kind, s["pos"] as Vector2, s["dir"] as Vector2, click as Vector2)


## Removes stop [param i] (demolish tool).
func remove(i: int) -> void:
	var before := MapState.capture(map)
	var name := str(NAMES.get(str(map.stops[i].get("art", "")), "Haltepunkt"))
	map.stops.remove_at(i)
	_record("%s entfernen" % name, before)
	message.emit("%s entfernt" % name)


## Index of the stop whose post is at [param at]; -1 if none.
func marked_near(at: Vector2) -> int:
	for i: int in map.stops.size():
		var p := _post_spot(map.stops[i])
		if Vector2(p.x, p.z).distance_to(at) <= NEAR_M:
			return i
	return -1


func _record(label: String, before: Dictionary) -> void:
	if _history != null:
		_history.record(label, before, MapState.capture(map))
	refresh()


static func _post_spot(stop: Dictionary) -> Vector3:
	var d := StreetStops.direction(stop)
	var at := Vector2(float(stop.get("x", 0.0)), float(stop.get("z", 0.0)))
	at += Vector2(-d.y, d.x) * SIDE_M
	return Vector3(at.x, 6.0, at.y)


func _ground(screen: Vector2) -> Variant:
	var k := Vector2(_sv.size) / _sv.get_tree().root.get_visible_rect().size
	return cam.ground_point(screen * k)


func _post(color: Color, alpha: float) -> Node3D:
	var root := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 12.0
	root.mesh = cyl
	var cap := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(5.0, 2.4, 5.0)
	cap.mesh = box
	cap.position.y = 7.2
	root.add_child(cap)
	_tint(root, color, alpha)
	return root


func _tint(post: Node3D, color: Color, alpha: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color, alpha)
	mat.emission_enabled = true
	mat.emission = NeonPalette.hdr(color, 2.0)
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var meshes := post.find_children("*", "MeshInstance3D", true, false)
	for m: MeshInstance3D in [post as MeshInstance3D] + meshes:
		m.material_override = mat
