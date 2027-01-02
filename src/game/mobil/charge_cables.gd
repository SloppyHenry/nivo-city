class_name ChargeCables
extends Node3D
## Cables between charging stations and the cars that charge there ([MobilView]). Display only.

const COLOR := NeonPalette.BRIDGE
const GLOW := NeonPalette.NEON_GREEN
## Thickness, corners around it and points along it.
const RADIUS := 0.028
const CORNERS := 8
const POINTS := 24
## Where the cable leaves the post (m in front of its middle, above the ground).
const POST := Vector2(0.2, 0.85)
## The socket of a car: height and distance behind its middle (m).
const SOCKET := Vector2(0.72, 1.25)
## Half a car's width; the plug sits in the side of a wider one.
const HALF_WIDTH := 0.86
## How far the cable hangs through at most (m); it never sinks into the ground.
const SAG := 0.75
const PLUG := Vector3(0.12, 0.14, 0.12)

## Key (own car "" or player id) -> [its cable, what it was made for].
var _cables := {}


## Shows the cable of the car [param key] at [param spot] ({x, z, yaw}) to [param station];
## without either it goes. [param post] and [param ground]: height of the ground at both ends.
func plug(key: String, station: Dictionary, spot: Dictionary, post: float, ground: float) -> void:
	var made := [station.get("id"), spot.get("x"), spot.get("z"), spot.get("yaw"), post, ground]
	if _cables.has(key):
		if _cables[key][1] == made:
			return
		(_cables[key][0] as Node).queue_free()
		_cables.erase(key)
	if station.is_empty() or not spot.has("x") or not spot.has("z"):
		return
	var ends := ends_of(station, spot, post, ground)
	var line := hang(ends[0], ends[1], post, ground)
	var cable := MeshInstance3D.new()
	cable.mesh = tube(line)
	cable.material_override = _material()
	add_child(cable)
	for at: Vector3 in ends:
		var plug_mesh := BoxMesh.new()
		plug_mesh.size = PLUG
		var head := MeshInstance3D.new()
		head.mesh = plug_mesh
		head.material_override = MobilView._glow(GLOW, 1.0)
		head.position = at
		cable.add_child(head)
	_cables[key] = [cable, made]


## [at the post, at the socket on the car's side that is nearer to it].
static func ends_of(
	station: Dictionary, spot: Dictionary, post: float, ground: float
) -> Array[Vector3]:
	var foot := Vector3(float(station["x"]), post, float(station["z"]))
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, float(station.get("yaw", 0.0)))
	var from := foot + ahead * POST.x + Vector3.UP * POST.y
	var car := Transform3D(
		Basis(Vector3.UP, float(spot.get("yaw", 0.0))),
		Vector3(float(spot["x"]), ground, float(spot["z"]))
	)
	var left := car * Vector3(-HALF_WIDTH, SOCKET.x, SOCKET.y)
	var right := car * Vector3(HALF_WIDTH, SOCKET.x, SOCKET.y)
	return [from, left if left.distance_to(from) < right.distance_to(from) else right]


## Points of a cable from [param a] to [param b], lying on the ground where it would sink in.
static func hang(a: Vector3, b: Vector3, ground_a: float, ground_b: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var sag := minf(SAG, 0.25 + 0.15 * a.distance_to(b))
	for i: int in POINTS + 1:
		var t := float(i) / POINTS
		var p := a.lerp(b, t)
		p.y = maxf(p.y - sag * 4.0 * t * (1.0 - t), lerpf(ground_a, ground_b, t) + RADIUS)
		out.append(p)
	return out


static func tube(line: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in line.size():
		var way := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		var side := way.cross(Vector3.UP)
		side = side.normalized() if side.length() > 0.001 else Vector3.RIGHT
		var up := side.cross(way).normalized()
		for k: int in CORNERS:
			var out := side * cos(TAU * k / CORNERS) + up * sin(TAU * k / CORNERS)
			st.set_normal(out)
			st.add_vertex(line[i] + out * RADIUS)
	for i: int in line.size() - 1:
		for k: int in CORNERS:
			var a := i * CORNERS + k
			var b := i * CORNERS + (k + 1) % CORNERS
			for v: int in [a, b, a + CORNERS, b, b + CORNERS, a + CORNERS]:
				st.add_index(v)
	return st.commit()


static func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR
	mat.roughness = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
