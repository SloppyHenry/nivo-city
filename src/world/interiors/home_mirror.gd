class_name HomeMirror
extends Node3D
## A wall mirror in the own apartment that really reflects: a second camera sits mirrored
## behind the glass and sees the room through an off-axis frustum whose near plane is the
## glass itself, so nothing behind the wall shows. It renders into a small pixel texture
## (the city's pixel look) and only while the player's camera is close and in front.
## Standing in front of it the player can change the look ([method near]).

const GROUP := &"home_mirror"
const SHADER := preload("res://src/world/interiors/home_mirror.gdshader")
## Texture pixels per metre of glass.
const PIXELS_PER_M := 120.0
## Share of the frame that is glass.
const GLASS := 0.82
## The mirror renders while the camera is this close (m).
const ACTIVE_M := 6.0
## The player can use it this close to the glass (m).
const REACH := 1.5
## Render layer of the glass, hidden from its own camera.
## (20 belongs to [SnowShelter], which hides it from the player's camera.)
const GLASS_LAYER := 1 << 18
const FAR := 40.0

var glass := Vector2(0.5, 0.65)
## Something else beside the mirror is meant right now ([HomeUse]): F is not for the mirror.
var passed := false
var _view := SubViewport.new()
var _cam := Camera3D.new()


## Adds a mirror for the wall piece [param piece] (`x, y, z, wand`) of catalog size [param def]
## to [param holder] (room-local). Null for pieces that do not hang on a wall.
static func attach(holder: Node3D, piece: Dictionary, def: Dictionary) -> HomeMirror:
	var normal := wall_normal(str(piece.get("wand", "")))
	if normal == Vector3.ZERO:
		return null
	var m := HomeMirror.new()
	var h := float(def.get("hoehe", 0.8))
	m.glass = Vector2(float(def.get("breite", 0.6)), h) * GLASS
	var front := float(def.get("tiefe", 0.05)) * 0.5 + 0.006
	var at := Vector3(float(piece["x"]), float(piece["y"]) + h * 0.5, float(piece["z"]))
	m.position = at + normal * front
	m.basis = Basis.looking_at(-normal, Vector3.UP)
	holder.add_child(m)
	return m


## Direction into the room for a piece on wall [param wand] ("+x" hangs on the +x wall).
static func wall_normal(wand: String) -> Vector3:
	match wand:
		"+x":
			return Vector3.LEFT
		"-x":
			return Vector3.RIGHT
		"+z":
			return Vector3.FORWARD
		"-z":
			return Vector3.BACK
	return Vector3.ZERO


## The mirror whose glass [param p] (global) stands in front of within [constant REACH];
## [param any]: also one that is [member passed].
static func near(tree: SceneTree, p: Vector3, any := false) -> HomeMirror:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var m := node as HomeMirror
		if m.passed and not any:
			continue
		var d := p - m.global_position
		d.y = 0.0
		if d.length() <= REACH and d.dot(m.global_basis.z) > 0.1:
			return m
	return null


func _ready() -> void:
	name = "Spiegel"
	add_to_group(GROUP)
	_view.size = Vector2i(
		maxi(8, roundi(glass.x * PIXELS_PER_M)), maxi(8, roundi(glass.y * PIXELS_PER_M))
	)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.projection = Camera3D.PROJECTION_FRUSTUM
	_cam.cull_mask = 0xFFFFF & ~(GLASS_LAYER | 1 << (SnowShelter.PASS_LAYER - 1))
	_cam.current = true
	_view.add_child(_cam)
	add_child(_view)
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = glass
	quad.mesh = mesh
	quad.layers = GLASS_LAYER
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("view", _view.get_texture())
	mat.set_shader_parameter("tint", NeonPalette.STONE)
	quad.material_override = mat
	add_child(quad)


func _process(_delta: float) -> void:
	var main := get_viewport().get_camera_3d()
	var box := (
		global_transform
		* AABB(Vector3(-glass.x, -glass.y, 0.0) * 0.5, Vector3(glass.x, glass.y, 0.0))
	)
	var on := (
		main != null
		and HomeWindow.in_frustum(box, main.get_frustum())
		and update_camera(main.global_position)
	)
	_view.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	)


## Places the mirrored camera for the eye at [param eye]; false if the eye is behind the glass
## or too far away (then the mirror does not render).
func update_camera(eye: Vector3) -> bool:
	var c := global_position
	var n := global_basis.z.normalized()
	var u := global_basis.y.normalized()
	var r := global_basis.x.normalized()
	var d := (eye - c).dot(n)
	if d < 0.05 or eye.distance_to(c) > ACTIVE_M:
		return false
	var mirrored := eye - 2.0 * d * n
	_cam.global_transform = Transform3D(Basis(-r, u, -n), mirrored)
	var v := c - mirrored
	_cam.set_frustum(glass.y, Vector2(v.dot(-r), v.dot(u)), d, FAR)
	return true
