class_name CityMirror
extends Node3D
## Surroundings of the water as four small pictures (north, east, south, west), taken from just
## above the surface. The water shader mirrors them: this is how the simple level shows the
## lights of the city, and the full level what lies outside the screen. The pictures are only
## renewed when the camera comes to another stretch of water, one per frame.

const GROUP := &"city_mirror"
## Edge of a picture in px.
const SIZE := 256
## Render layer of water and mist, left out of the pictures.
const WATER_LAYER := 17
## Render layer of what only the map editor shows (glowing far streets), left out as well.
const EDITOR_LAYER := 18
## Render layer of what moves (figures, the own car, traffic): the pictures are renewed
## rarely, so a car caught right at the camera would hang in the mirror as a big frozen block.
const MOVER_LAYER := SnowShelter.MOVING_LAYER
## Everything but the water and helpers on the upper layers (snow pass quad, mirror glass).
## terrain_core.gdshaderinc knows the pictures by this mask.
const SEEN := 0x7FFF
## Slope of the lower picture edge is LIFT - 1, of the upper one LIFT + 1.
const LIFT := 0.7
## Near plane in m: what stands closer to the picture's place (a parked truck at the bank)
## cannot be mirrored right and would hang cut off at the picture edge; the view is the same.
const NEAR := 6.0
const FAR := 1200.0
## Height of the pictures above the water in m.
const ABOVE := 1.0
## No pictures for water farther away than this (m).
const REACH := 500.0
## A new place must be this much closer (m).
const CLOSER := 12.0
## Frames between two looks for the nearest place.
const LOOK_EVERY := 20
## Seconds until the pictures are taken once more (houses may still be loading).
const AGAIN_S := 3.0
const NOWHERE := Vector3.INF

## Number of pictures taken so far.
var taken := 0

var _views: Array[SubViewport] = []
var _cams: Array[Camera3D] = []
var _served := {}
var _at := NOWHERE
var _next := -1
var _again := 0.0


## The mirror of the scene around [param node]; the first caller creates it.
static func of(node: Node3D) -> CityMirror:
	for n: Node in node.get_tree().get_nodes_in_group(GROUP):
		if node.get_viewport().is_ancestor_of(n) and not n.is_queued_for_deletion():
			return n as CityMirror
	var m := CityMirror.new()
	m.name = "Stadtspiegel"
	m.add_to_group(GROUP)
	node.add_child(m)
	return m


## Puts [param root] and everything added below it later on [constant MOVER_LAYER]: the
## main camera still sees it, the pictures do not.
static func leave_out(root: Node) -> void:
	_mark(root)


static func _mark(n: Node) -> void:
	var g := n as GeometryInstance3D
	if g != null:
		g.layers = 1 << (MOVER_LAYER - 1)
	if not n.has_meta(&"mirror_left_out"):
		n.set_meta(&"mirror_left_out", true)
		n.child_entered_tree.connect(func(c: Node) -> void: CityMirror._mark(c))
	for c: Node in n.get_children():
		_mark(c)


## Water of [param by]: places on it (at water height) and the materials that mirror.
func serve(by: Object, places: PackedVector3Array, materials: Array[WaterMaterial]) -> void:
	_served[by.get_instance_id()] = [places, materials]
	for m: WaterMaterial in materials:
		for i: int in 4:
			m.set_shader_parameter("mirror_%d" % i, _views[i].get_texture())
	_at = NOWHERE


## Takes all pictures again, one per frame.
func renew() -> void:
	if _at != NOWHERE:
		_next = 0


func _init() -> void:
	for i: int in 4:
		var v := SubViewport.new()
		v.size = Vector2i(SIZE, SIZE)
		v.transparent_bg = true
		v.use_hdr_2d = true
		v.mesh_lod_threshold = 4.0
		v.positional_shadow_atlas_size = 0
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var c := Camera3D.new()
		c.cull_mask = SEEN
		c.set_frustum(NEAR * 2.0, Vector2(0.0, NEAR * LIFT), NEAR, FAR)
		v.add_child(c)
		add_child(v)
		_views.append(v)
		_cams.append(c)


func _process(delta: float) -> void:
	if not WaterMaterial.fresh:
		return
	if _next >= 0:
		_take()
		return
	if _again > 0.0:
		_again -= delta
		if _again <= 0.0:
			renew()
	if Engine.get_process_frames() % LOOK_EVERY == 0:
		_look()


func _look() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var best := NOWHERE
	var dist := REACH
	for s: Array in _served.values():
		for p: Vector3 in s[0] as PackedVector3Array:
			var d := p.distance_to(eye)
			if d < dist:
				dist = d
				best = p
	if best == NOWHERE or (_at != NOWHERE and _at.distance_to(eye) < dist + CLOSER):
		return
	_at = best
	_next = 0
	_again = AGAIN_S


## Next picture; after the last one the materials learn the new place.
func _take() -> void:
	var c := _cams[_next]
	c.environment = _plain_environment()
	c.global_transform = Transform3D(Basis(Vector3.UP, -_next * PI * 0.5), _at + Vector3.UP * ABOVE)
	_views[_next].render_target_update_mode = SubViewport.UPDATE_ONCE
	taken += 1
	_next += 1
	if _next < 4:
		return
	_next = -1
	for s: Array in _served.values():
		for m: WaterMaterial in s[1]:
			m.set_shader_parameter(&"mirror_at", _at + Vector3.UP * ABOVE)
			m.set_shader_parameter(&"mirror_on", 1.0)


## The scene's environment without sky, fog and picture effects: only what stands around.
func _plain_environment() -> Environment:
	var scene := get_world_3d().environment
	var env: Environment = scene.duplicate() if scene != null else Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = false
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.ssr_enabled = false
	env.ssao_enabled = false
	env.adjustment_enabled = false
	return env
