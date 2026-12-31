class_name WheelLook
extends RefCounted
## Turning parts of a big wheel as few meshes, one set per distance, and the light programs of its
## neon.

const GLOW := "vx_bild_fg_leuchten"
## Programs of the desk: colours that follow each other, seconds per colour; none = as painted.
const PROGRAMS: Array[Array] = [
	[[], 1.0],
	[[NeonPalette.NEON_PINK, NeonPalette.NEON_CYAN], 6.0],
	[[NeonPalette.LAMP_WARM, NeonPalette.NEON_ORANGE], 8.0],
	[[NeonPalette.NEON_CYAN, NeonPalette.NEON_VIOLET], 8.0],
	[[NeonPalette.NEON_GREEN, NeonPalette.NEON_CYAN], 6.0],
	[[NeonPalette.NEON_YELLOW, NeonPalette.NEON_PINK, NeonPalette.NEON_CYAN], 3.0],
	[[NeonPalette.MOON], 1.0],
	[[NeonPalette.NEON_PINK], 1.0],
]

var _glow: StandardMaterial3D = null
var _shown := Color.TRANSPARENT


## All meshes below [param part] around its own middle in one, without those ending in one of [param skip].
func merged(part: Node3D, skip: PackedStringArray) -> ArrayMesh:
	part.transform = Transform3D()  # flattening counts the place of the part itself
	var mesh := GlbFlattener.flatten(part, skip)
	return _own(mesh)


## The first mesh below [param part], which itself stands at the origin.
func single(part: Node3D) -> ArrayMesh:
	var root := Node3D.new()
	var copy := part.duplicate() as Node3D
	copy.transform = Transform3D()
	root.add_child(copy)
	var mesh := _own(GlbFlattener.flatten(root, PackedStringArray()))
	root.free()
	return mesh


## A copy of [param mesh] whose neon follows the program.
func _own(mesh: ArrayMesh) -> ArrayMesh:
	for s: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		if mat != null and mat.resource_name.begins_with(GLOW):
			if _glow == null:
				_glow = mat.duplicate() as StandardMaterial3D
			mesh.surface_set_material(s, _glow)
	return mesh


## Colours the neon for [param program] at the time [param now] (s).
func run(program: int, now: float) -> void:
	if _glow == null:
		return
	var color := color_of(program, now)
	if color.is_equal_approx(_shown):
		return
	_shown = color
	_glow.albedo_color = color
	_glow.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_glow.emission = color


static func color_of(program: int, now: float) -> Color:
	var colors: Array = PROGRAMS[program % PROGRAMS.size()][0]
	if colors.is_empty():
		return Color.WHITE
	var at := fposmod(now / float(PROGRAMS[program % PROGRAMS.size()][1]), colors.size())
	var from: Color = colors[int(at)]
	var share := smoothstep(0.0, 1.0, at - int(at))
	return from.lerp(colors[(int(at) + 1) % colors.size()], share)
