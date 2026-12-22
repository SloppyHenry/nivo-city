class_name RevolvingDoorBody
extends RefCounted
## Collision of one revolving door: the drum's two side walls stand still, the four wings turn
## with the wing mesh. A turning wing carries the walking figure along instead of passing
## through it ([method carry]). Shapes in the door's own space: wings along ±x and ±z, the
## openings of the drum towards ±z (in and out), its walls around ±x.

## Half the angle each drum wall covers around ±x (degrees).
const WALL_HALF_DEG := 50.0
const WALL_PIECES := 5
const THICK := 0.08
const HEIGHT := 2.4
## Radius of the walking figure (as [InteriorBody]) plus a little air.
const FIGURE := 0.36


## Static drum walls of radius [param radius] as a body in the door's space.
static func drum(radius: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Trommel"
	var step := deg_to_rad(WALL_HALF_DEG * 2.0 / WALL_PIECES)
	var length := 2.0 * radius * sin(step * 0.5) + THICK
	for side: float in [0.0, PI]:
		for i: int in WALL_PIECES:
			var a := side - deg_to_rad(WALL_HALF_DEG) + step * (i + 0.5)
			_add_box(body, Vector3(length, HEIGHT, THICK), a, radius)
	return body


## The four wings of radius [param wing] as a body; child of the turning wing mesh.
static func wings(wing: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Fluegel"
	for i: int in 4:
		var box := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(wing, HEIGHT, THICK)
		box.shape = shape
		var a := PI * 0.5 * i
		box.basis = Basis(Vector3.UP, a)
		box.position = Basis(Vector3.UP, a) * Vector3(wing * 0.5, HEIGHT * 0.5, 0.0)
		body.add_child(box)
	return body


## Offset that keeps the figure at [param p] (door space, unturned) in its compartment while the
## wings turn from [param before] to [param after] degrees; zero if no wing reaches it.
static func carry(p: Vector3, before: float, after: float, wing: float) -> Vector3:
	var flat := Vector2(p.x, -p.z)
	var r := flat.length()
	if r >= wing + FIGURE:
		return Vector3.ZERO
	# Angle past the wing behind the figure, before and after this turn (0 to a quarter).
	var quarter := PI * 0.5
	var behind := fposmod(flat.angle() - deg_to_rad(before), quarter)
	var moved := deg_to_rad(wrapf(after - before, -180.0, 180.0))
	# Too close to the axis for the figure to fit between two wings: outward.
	var out := maxf(r, FIGURE * sqrt(2.0))
	var gap := asin(minf(FIGURE / out, 1.0))
	if out > wing:  # only the tips reach the figure
		gap = acos(
			clampf((out * out + wing * wing - FIGURE * FIGURE) / (2.0 * out * wing), -1.0, 1.0)
		)
	var kept := clampf(behind - moved, gap, quarter - gap)
	if is_equal_approx(kept, behind - moved) and is_equal_approx(out, r):
		return Vector3.ZERO
	var to := Vector2.from_angle(flat.angle() - behind + moved + kept) * out
	return Vector3(to.x - flat.x, 0.0, -(to.y - flat.y))


static func _add_box(body: StaticBody3D, size: Vector3, angle: float, radius: float) -> void:
	var box := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	box.shape = shape
	# Tangent piece at polar angle [angle] (as Basis(UP, angle) turns +x).
	box.basis = Basis(Vector3.UP, angle + PI * 0.5)
	box.position = Basis(Vector3.UP, angle) * Vector3(radius, HEIGHT * 0.5, 0.0)
	body.add_child(box)
