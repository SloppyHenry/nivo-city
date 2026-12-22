class_name PlayerStartTool
extends RefCounted
## Player start tool: puts the start point on the nearest drivable street
## and keeps a glowing marker plus a mouse ghost in the 3D world.

signal message(text: String)

const MAX_DIST := 40.0
const MARKER_NAME := "SpielerstartMarker"
const GHOST_NAME := "SpielerstartGeist"

var active := false
var map: MapData
var cam: BuildCamera

var _sv: SubViewport
var _history: BuildHistory
var _scene: Node3D
var _marker: Node3D
var _ghost: Node3D
var _build_visible := true


func setup(
	p_map: MapData, p_scene: Node3D, p_cam: BuildCamera, p_sv: SubViewport, p_history: BuildHistory
) -> void:
	map = p_map
	_scene = p_scene
	cam = p_cam
	_sv = p_sv
	_history = p_history
	_marker = _make_marker(MARKER_NAME, NeonPalette.NEON_GREEN, 1.0)
	_ghost = _make_marker(GHOST_NAME, NeonPalette.NEON_CYAN, 0.35)
	_scene.add_child(_marker)
	_scene.add_child(_ghost)
	_ghost.visible = false
	_update_marker()


func set_active(on: bool) -> void:
	active = on
	_ghost.visible = on and _build_visible


## Hides the marker while playing; shows it again while building.
func set_build_visible(on: bool) -> void:
	_build_visible = on
	_marker.visible = on
	_ghost.visible = on and active


## Undo/redo: takes the start from a history state.
func restore(state: Dictionary) -> void:
	if not state.has("player_start") or map == null:
		return
	map.player_start = (state["player_start"] as Dictionary).duplicate(true)
	_update_marker()


## Mouse movement: the ghost follows the ground point under the pointer.
func motion(event: InputEventMouseMotion) -> void:
	if not active or cam == null or _sv == null:
		return
	var p: Variant = _ground(event.position)
	if p == null:
		_ghost.visible = false
		return
	var s := MapGeometry.nearest_street(map, p)
	var place: Vector2 = (s["pos"] as Vector2) if not s.is_empty() else p
	_ghost.position = Vector3(place.x, 0.4, place.y)
	_ghost.visible = _build_visible


## Left click sets the start; clicks too far away report it and change nothing.
func input(event: InputEvent) -> bool:
	if not active or map == null or cam == null or _sv == null:
		return false
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return false
	var p: Variant = _ground(mb.position)
	if p == null:
		message.emit("Start nur auf Straßen")
		return true
	var s := MapGeometry.nearest_street(map, p)
	if s.is_empty() or (s["pos"] as Vector2).distance_to(p as Vector2) > MAX_DIST:
		message.emit("Start nur auf Straßen")
		return true
	var pos: Vector2 = s["pos"]
	var dir: Vector2 = s["dir"]
	var before := MapState.capture(map)
	map.player_start = {
		"x": pos.x,
		"z": pos.y,
		"rot": rad_to_deg(atan2(dir.x, dir.y)),
		"gesetzt": true,
	}
	if _history != null:
		_history.record("Spielerstart setzen", before, MapState.capture(map))
	message.emit("Start gesetzt")
	_update_marker()
	return true


func _ground(screen: Vector2) -> Variant:
	var k := Vector2(_sv.size) / _sv.get_tree().root.get_visible_rect().size
	return cam.ground_point(screen * k)


func _update_marker() -> void:
	if _marker == null or map == null:
		return
	var p: Dictionary = map.player_start
	var x := float(p.get("x", 0.0))
	var z := float(p.get("z", 0.0))
	_marker.position = Vector3(x, 0.0, z)
	_marker.visible = _build_visible and bool(p.get("gesetzt", false))


func _make_marker(node_name: String, color: Color, alpha: float) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var mat := _material(color, alpha)
	var shaft := MeshInstance3D.new()
	shaft.name = "Saeule"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.9
	cyl.bottom_radius = 0.9
	cyl.height = 10.0
	shaft.mesh = cyl
	shaft.position.y = 5.0
	shaft.material_override = mat
	root.add_child(shaft)
	var tip := MeshInstance3D.new()
	tip.name = "Spitze"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 2.4
	cone.height = 5.0
	tip.mesh = cone
	tip.position.y = 12.5
	tip.material_override = mat
	root.add_child(tip)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var disc := CylinderMesh.new()
	disc.top_radius = 4.0
	disc.bottom_radius = 4.0
	disc.height = 0.3
	ring.mesh = disc
	ring.material_override = mat
	root.add_child(ring)
	return root


func _material(color: Color, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var c := Color(color.r, color.g, color.b, alpha)
	mat.albedo_color = c
	mat.emission_enabled = true
	# Only a little glow: the light has to shape it, or column and ring melt into one patch.
	mat.emission = color
	mat.emission_energy_multiplier = 0.4
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat
