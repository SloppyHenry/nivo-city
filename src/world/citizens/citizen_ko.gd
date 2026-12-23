class_name CitizenKo
extends RefCounted
## Display of a knocked-out person: the body tips onto its back and the monitor head shows
## one big K.O. instead of a face. The simulation decides when ([param tilt] 0 upright, 1 flat).

## Code of [code]Hit::code[/code] for knocked out.
const OUT := 2
## Height of the lying body above the ground (m), so the back does not sink in.
const LYING_Y := 0.16
## Pixel letters of "K.O", the dot with room on both sides.
const GLYPHS: Array[String] = [
	"#...#...#####",
	"#..#....#...#",
	"#.#.....#...#",
	"##......#...#",
	"#.#.....#...#",
	"#..#....#...#",
	"#...#.#.#####",
]
const SCREEN := Vector2i(15, 9)
## Front of the voxel head and size of the screen on it (m).
const VOXEL_AT := Vector3(0.0, 1.5, 0.225)
const VOXEL_SIZE := Vector2(0.4, 0.19)
const NODE_NAME := "KoScreen"
## The screen while it is up, on the body.
const SCREEN_META := &"ko_screen"

static var _material: StandardMaterial3D = null


## Applies the lying angle and the face to [param body].
static func show_on(body: CitizenBody, tilt: float, out: bool) -> void:
	if tilt > 0.0 or body.has_meta(&"ko"):
		body.rotation.x = -PI * 0.5 * tilt
		body.rotation.z = 0.0
		# On top of the pose's own drop (sitting against a wall); pose_at sets it anew.
		body.position.y += LYING_Y * tilt
		if tilt > 0.0:
			body.set_meta(&"ko", true)
		else:
			body.remove_meta(&"ko")
	if out == body.has_meta(SCREEN_META):
		return
	if out:
		body.set_meta(SCREEN_META, attach(body, NODE_NAME, material()))
		return
	var screen: Variant = body.get_meta(SCREEN_META)
	body.remove_meta(SCREEN_META)
	if is_instance_valid(screen):
		var glass := (screen as Node).get_parent() as MeshInstance3D
		if glass != null:
			MonitorFace.set_lit(glass, true)
		(screen as Node).queue_free()


## Puts a screen with [param mat] over the face of [param body].
static func attach(body: CitizenBody, label: String, mat: Material) -> MeshInstance3D:
	var head := body.find_child("Head*", true, false) as Node3D
	var smooth := body.get_node_or_null("V2Body") as Node3D
	var mi := MeshInstance3D.new()
	mi.name = label
	var quad := QuadMesh.new()
	quad.material = mat
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if smooth != null and smooth.visible:
		var glass := _screen_of(smooth)
		if not glass.is_empty():
			var box: AABB = glass[1]
			quad.size = Vector2(box.size.x, minf(box.size.y, box.size.x * 0.55))
			(glass[0] as Node3D).add_child(mi)
			MonitorFace.set_lit(glass[0] as MeshInstance3D, false)
			mi.position = box.get_center() + Vector3(0.0, 0.0, box.size.z * 0.5 + 0.012)
			return mi
	quad.size = VOXEL_SIZE
	var parent: Node3D = body.upper if head == null else body
	parent.add_child(mi)
	mi.position = VOXEL_AT - parent.position
	return mi


## [mesh instance, box of its "bildschirm" surface] of the monitor head, or [].
static func _screen_of(root: Node3D) -> Array:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		for s: int in mesh.get_surface_count():
			if V2Materials._surface_name(mesh, s) != "bildschirm":
				continue
			var points: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var box := AABB(points[0], Vector3.ZERO)
			for p: Vector3 in points:
				box = box.expand(p)
			return [mi, box]
	return []


## The screen with one big "K.O".
static func image() -> Image:
	var img := Image.create_empty(SCREEN.x, SCREEN.y, false, Image.FORMAT_RGBA8)
	img.fill(NeonPalette.NIGHT_SKY)
	for y: int in GLYPHS.size():
		for x: int in GLYPHS[y].length():
			if GLYPHS[y][x] == "#":
				img.set_pixel(1 + x, 1 + y, NeonPalette.NEON_PINK)
	return img


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_texture = ImageTexture.create_from_image(image())
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.render_priority = 2
	return _material
