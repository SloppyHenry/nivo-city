class_name UnderwaterLife
extends Node3D
## Drifting specks around the camera, bubbles from the diving figure and a few small fish
## schools that swerve away from the camera. Only looks, nothing goes over the network; the
## schools' homes come from the position ([UnderwaterScatter.hash01]).

const SCHOOL_CELL := 18.0
const SCHOOL_SIZE := 22
const SCHOOL_SHARE := 0.7
const SHY := 1.6
## Share of the fish with a glowing stripe; the rest stays calm so these stand out.
const GLOW_SHARE := 0.2
const SPECKS_FULL := 400
const SPECKS_SIMPLE := 140

const SPECK_SHADER: Shader = preload("res://src/world/terrain/water/underwater_speck.gdshader")
const FISH_SHADER: Shader = preload("res://src/world/terrain/water/underwater_fish.gdshader")
var _specks: GPUParticles3D
var _bubbles: GPUParticles3D
var _fish: MultiMeshInstance3D
var _t := 0.0


func _ready() -> void:
	top_level = true
	var full := UnderwaterHaze.full_quality()
	_specks = _particles(SPECKS_FULL if full else SPECKS_SIMPLE, 0.012, 6.0, Vector3(8, 5, 8), 0.16)
	var speck := ShaderMaterial.new()
	speck.shader = SPECK_SHADER
	speck.set_shader_parameter(&"color", Color(NeonPalette.WATER_SPARK, 0.16))
	speck.set_shader_parameter(&"glow", NeonPalette.NEON_CYAN)
	speck.render_priority = 127
	(_specks.draw_pass_1 as QuadMesh).material = speck
	_bubbles = _particles(18, 0.03, 2.5, Vector3(0.12, 0.05, 0.12), 0.6)
	var pm := _bubbles.process_material as ParticleProcessMaterial
	pm.gravity = Vector3(0.0, 1.4, 0.0)
	_fish = _make_fish()


func follow(cam: Camera3D, s: WaterSample, diver: Node3D, delta: float) -> void:
	_t += delta
	_specks.global_position = cam.global_position
	var diving := diver != null and diver.global_position.y + 1.5 < s.level
	_bubbles.emitting = diving
	if diver != null:
		_bubbles.global_position = diver.global_position + Vector3(0.0, 1.6, 0.0)
	_move_fish(cam.global_position)


## Centre of the nearest fish shown now (for pictures); null without fish.
func nearest_fish(from: Vector3) -> Variant:
	var mm := _fish.multimesh
	var best: Variant = null
	for i: int in mm.visible_instance_count:
		var o := _fish.global_transform * mm.get_instance_transform(i).origin
		if best == null or o.distance_to(from) < (best as Vector3).distance_to(from):
			best = o
	if best == null:
		return null
	# Middle of the school around the nearest fish (the camera aims at the school, not a fish).
	var sum := Vector3.ZERO
	var n := 0
	for i: int in mm.visible_instance_count:
		var o := _fish.global_transform * mm.get_instance_transform(i).origin
		if o.distance_to(best) < 3.0:
			sum += o
			n += 1
	return sum / float(n)


## Fish inside the view of [param cam] (for the acceptance log).
func fish_in_view(cam: Camera3D) -> int:
	var mm := _fish.multimesh
	var n := 0
	for i: int in mm.visible_instance_count:
		if cam.is_position_in_frustum(_fish.global_transform * mm.get_instance_transform(i).origin):
			n += 1
	return n


func _move_fish(cam: Vector3) -> void:
	var mm := _fish.multimesh
	var home := Vector2i(floori(cam.x / SCHOOL_CELL), floori(cam.z / SCHOOL_CELL))
	var n := 0
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var c := home + Vector2i(dx, dz)
			if UnderwaterScatter.hash01(c, 9) > SCHOOL_SHARE:
				continue
			n = _school(mm, n, c, cam)
	mm.visible_instance_count = n


func _school(mm: MultiMesh, n: int, c: Vector2i, cam: Vector3) -> int:
	var mid := (Vector2(c) + Vector2(0.5, 0.5)) * SCHOOL_CELL
	var w := WaterQuery.at(mid)
	if not w.wet() or w.depth < 1.2:
		return n
	var y := lerpf(w.bed + 0.5, w.level - 0.6, UnderwaterScatter.hash01(c, 10))
	var phase := UnderwaterScatter.hash01(c, 11) * TAU + _t * 0.25
	var center := Vector3(mid.x + cos(phase) * 5.0, y, mid.y + sin(phase) * 5.0)
	var turn := Basis.looking_at(Vector3(-sin(phase), 0.0, cos(phase)))
	for i: int in SCHOOL_SIZE:
		if n >= mm.instance_count:
			return n
		var o := Vector3(
			sin(i * 2.3 + _t) * 1.3, sin(i * 1.7 + _t * 1.3) * 0.35, cos(i * 3.1 + _t) * 1.3
		)
		var p := center + o
		var away := p - cam
		if away.length() < SHY:
			p = cam + away.normalized() * SHY
		var size := 1.4 + 0.9 * UnderwaterScatter.hash01(c, 40 + i)
		mm.set_instance_transform(n, Transform3D(turn.scaled(Vector3.ONE * size), p))
		n += 1
	return n


func _make_fish() -> MultiMeshInstance3D:
	var body := _fish_mesh()
	var mat := _fish_material()
	body.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = body
	mm.instance_count = SCHOOL_SIZE * 9
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	add_child(node)
	return node


## Blue-silver flank; a few fish carry a glowing stripe ([code]underwater_fish.gdshader[/code]).
static func _fish_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FISH_SHADER
	mat.set_shader_parameter(&"color", NeonPalette.WATER.lerp(NeonPalette.MOON, 0.35))
	mat.set_shader_parameter(&"flank", NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.4))
	mat.set_shader_parameter(&"glow", NeonPalette.NEON_CYAN)
	mat.set_shader_parameter(&"glow_share", GLOW_SHARE)
	return mat


func _particles(
	amount: int, size: float, life: float, box: Vector3, alpha: float
) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.gravity = Vector3(0.0, -0.02, 0.0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.05
	pm.direction = Vector3.UP
	pm.spread = 180.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(NeonPalette.WATER_SPARK, alpha)
	# Fades out with distance (inverted fade: full near, gone at 7 m).
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 7.0
	m.distance_fade_max_distance = 2.0
	m.render_priority = 127  # after the under-water look, which redraws the screen
	q.material = m
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(-box - Vector3.ONE * 4.0, box * 2.0 + Vector3.ONE * 8.0)
	add_child(p)
	return p


## Slim fish of a few triangles: body as a flat diamond with a back ridge, forked tail. Nose
## at -z (the instance looks along its heading), 0.2 m long.
static func _fish_mesh() -> ArrayMesh:
	var nose := Vector3(0, 0, -0.1)
	var top := Vector3(0, 0.03, -0.02)
	var low := Vector3(0, -0.025, -0.02)
	var side_l := Vector3(-0.012, 0, -0.02)
	var side_r := Vector3(0.012, 0, -0.02)
	var root := Vector3(0, 0, 0.06)
	var tail_up := Vector3(0, 0.03, 0.1)
	var tail_dn := Vector3(0, -0.03, 0.1)
	var tris := PackedVector3Array(
		[
			nose,
			top,
			side_r,
			nose,
			side_r,
			low,
			nose,
			low,
			side_l,
			nose,
			side_l,
			top,
			top,
			root,
			side_r,
			side_r,
			root,
			low,
			low,
			root,
			side_l,
			side_l,
			root,
			top,
			root,
			tail_up,
			tail_dn,
		]
	)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in tris:
		st.add_vertex(v)
	st.generate_normals()
	return st.commit()
