class_name UmbrellaProp
extends MeshInstance3D
## An opened voxel umbrella over a citizen's head. It follows the hand
## ([member hand]) but stays upright, so the walk cycle doesn't swing it about.

## Voxel edge length (m), canopy radius in voxels and pole length (m).
const VOXEL := 0.08
const RADIUS := 8
const POLE := 1.5
## Canopy underside above the hand, and the gap kept above hair and hats (m).
const LIFT := 1.05
const CLEARANCE := 0.12
## Neon glow of rim and pattern, and the patterns: rim only, rim with
## spokes, rim with an inner ring.
const GLOW := 2.2
enum Pattern { RIM, SPOKES, RING }
const SPOKES := 8

## The shape per pattern and the materials per color and glow. Looks differ only in color:
## a mesh of its own for each cost up to 40 ms whenever a new one came into the city.
static var _shapes: Dictionary[int, ArrayMesh] = {}
static var _materials: Dictionary[Array, StandardMaterial3D] = {}

var hand: Node3D
## Top of the figure with hair or hat (m above its feet; < 0 = not measured yet).
var head_top := -1.0


func _init(color_index: int) -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dress(posmod(color_index, variants()))
	SnowShelter.skip(self)


## Opens above rain [param at] and closes when it is clearly less; [param body] carries it.
func open_in(rain: float, at: float, body: Node3D) -> void:
	if head_top < 0.0 and body.is_inside_tree():
		head_top = top_of(body)
	visible = rain > (at * 0.7 if visible else at)


## Number of looks: canopy color × neon color × pattern.
static func variants() -> int:
	return NeonPalette.UMBRELLAS.size() * NeonPalette.NEON_COLORS.size() * Pattern.size()


func _process(_delta: float) -> void:
	if hand == null or not is_inside_tree() or not visible:
		return
	var at := hand.global_position
	var parent := get_parent() as Node3D
	var yaw := 0.0
	if parent != null:
		yaw = parent.global_basis.get_euler().y
		# Raise the whole umbrella when the canopy would touch hair or a hat.
		var lowest := parent.global_position.y + maxf(head_top, 1.8) + CLEARANCE - LIFT
		at.y = maxf(at.y, lowest)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at)


## Shape and colors of look [param index].
func _dress(index: int) -> void:
	var rest := index / NeonPalette.UMBRELLAS.size()
	mesh = shape((rest / NeonPalette.NEON_COLORS.size()) % Pattern.size())
	var cloth := NeonPalette.UMBRELLAS[index % NeonPalette.UMBRELLAS.size()]
	var neon := NeonPalette.NEON_COLORS[rest % NeonPalette.NEON_COLORS.size()]
	set_surface_override_material(0, _material(cloth, false))
	set_surface_override_material(1, _material(neon, true))
	set_surface_override_material(2, _material(NeonPalette.UMBRELLA_POLE, false))


## Stepped dome with neon rim (and [param pattern]) plus pole, shared: surfaces cloth, neon, pole.
static func shape(pattern: int) -> ArrayMesh:
	if _shapes.has(pattern):
		return _shapes[pattern]
	var canopy := _begin()
	var glow := _begin()
	var cell := BoxMesh.new()
	cell.size = Vector3(VOXEL, VOXEL * 0.6, VOXEL)
	for x: int in range(-RADIUS, RADIUS + 1):
		for z: int in range(-RADIUS, RADIUS + 1):
			var r := sqrt(float(x * x + z * z))
			if r > RADIUS + 0.3:
				continue
			# Dome: higher in the middle, the rim hangs down.
			var y := LIFT + 0.3 * (1.0 - pow(r / RADIUS, 2.0))
			var lit := is_neon(x, z, r, pattern)
			var tool := glow if lit else canopy
			tool.append_from(cell, 0, Transform3D(Basis(), Vector3(x * VOXEL, y, z * VOXEL)))
	var out := ArrayMesh.new()
	canopy.commit(out)
	glow.commit(out)
	var pole := _begin()
	var stick := BoxMesh.new()
	stick.size = Vector3(0.025, POLE, 0.025)
	pole.append_from(stick, 0, Transform3D(Basis(), Vector3(0, LIFT - POLE * 0.5 + 0.2, 0)))
	pole.commit(out)
	_shapes[pattern] = out
	return out


## Whether the canopy voxel at [param x], [param z] (distance [param r]) glows.
static func is_neon(x: int, z: int, r: float, pattern: int) -> bool:
	if r > RADIUS - 0.7:
		return true
	match pattern:
		Pattern.SPOKES:
			var a := fposmod(atan2(float(z), float(x)) * SPOKES / TAU, 1.0)
			return r > 1.5 and (a < 0.12 or a > 0.88)
		Pattern.RING:
			return absf(r - RADIUS * 0.5) < 0.6
	return false


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _material(color: Color, neon: bool) -> StandardMaterial3D:
	var key := [color, neon]
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.45
	if neon:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = GLOW
	_materials[key] = mat
	return mat


## Highest point of all meshes under [param root] (head, hair, hat) above its origin.
static func top_of(root: Node3D) -> float:
	var top := 0.0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var box := root.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		top = maxf(top, box.end.y)
	return top
