class_name MetroLining
extends MeshInstance3D
## Closes the edge of the pavement around a staircase of the subway: the top step lies below the
## street, and without a riser one looks under the pavement. The wall follows the pavement, also
## where it slopes, and hangs behind the walls of the entrance. Its origin is that of the stairs.

const NATIVE := &"MeshCutNative"
## The wall ends below the first step and at the ceiling of the station (m).
const LOW := -0.72
## Beside the stairs it stands this far outside of the cut, inside the walls of the entrance (m).
const BEHIND := 0.02
## So far above the street the walls of the entrance hide it (m).
const IN_WALL := 0.1
## The pavement is asked this far beside the cut (m), at points not further apart than this.
const OUTSIDE := 0.04
const STEP := 0.1
## Height of the pavement above a level street (m).
const PAVEMENT := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT

static var _look: StandardMaterial3D = null


## Fits the wall to the pavement around the stairs at [param xf]: [param pavement] gives its
## height at (x, z), NAN = not known. On the three sides with a wall of the entrance it goes up
## to [param least] (above the stairs' origin) at least, hidden there.
func fit(xf: Transform3D, pavement: Callable, least := LOW) -> void:
	var arrays := arrays_for(xf, pavement, least)
	mesh = null
	if arrays.is_empty():
		return
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, _material())
	mesh = out


static func arrays_for(xf: Transform3D, pavement: Callable, least := LOW) -> Array:
	if not ClassDB.class_exists(NATIVE):
		return []
	var rim := _rim(xf, pavement, least)
	return ClassDB.class_call_static(NATIVE, &"lining", rim, LOW, Vector3.ZERO)


## Upper edge of the wall once around the opening, in the space of the stairs.
static func _rim(xf: Transform3D, pavement: Callable, least: float) -> PackedVector3Array:
	var x := MetroLayout.OPENING.x * 0.5 + GroundOpenings.MARGIN + BEHIND
	var z := MetroLayout.OPENING.y * 0.5
	var corners: Array[Vector2] = [
		Vector2(-x, -z), Vector2(x, -z), Vector2(x, z + BEHIND), Vector2(-x, z + BEHIND)
	]
	var out := PackedVector3Array()
	for i: int in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var beside := (b - a).normalized().rotated(-PI * 0.5) * OUTSIDE
		var n := ceili(a.distance_to(b) / STEP)
		for k: int in n + 1:
			var at := a.lerp(b, float(k) / n)
			var asked := xf * Vector3(at.x + beside.x, 0.0, at.y + beside.y)
			var y: float = pavement.call(asked.x, asked.z)
			y = PAVEMENT if is_nan(y) else y - xf.origin.y
			out.append(Vector3(at.x, y if i == 0 else maxf(y, least), at.y))
	return out


static func _material() -> StandardMaterial3D:
	if _look == null:
		_look = StandardMaterial3D.new()
		_look.albedo_color = NeonPalette.METAL
		_look.roughness = 0.9
	return _look
