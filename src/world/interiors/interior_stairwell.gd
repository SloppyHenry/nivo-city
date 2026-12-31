class_name InteriorStairwell
extends RefCounted
## The stairwell of a house of which only one floor stands at a time (houses with a lift): its
## walls, stairs and shut doors on all other floors, so one never looks into the open, and which
## floor has to stand for a figure on the stairs. Thread-safe except [method hang].

const NATIVE := &"InteriorShaftNative"
const FLIGHTS := "treppenlaeufe"
const ROOM := "treppenhaus"
## From inside the stairwell through the walls around it (m).
const WALL := 0.55
## From inside the stairwell to the outer face of its walls (m).
const FRAME := 0.3
## The floor changes when a figure is this share of a storey above or below its own.
const CHANGE := 0.55
const SEAM := 0.03
const FAR := 1000.0
const LIGHT_ENERGY := 0.3
## The hut on the roof has the dark walls of the facade and no other light.
const HUT_ENERGY := 1.6
const LIGHT_RANGE := 5.0
const LIGHT_HEIGHT := 2.1
## The floor lies this far above the storey line (m).
const FLOOR := 0.25

## Ground of the stairwell (model local xz), walls included.
var ground := Rect2()
var high := 3.0
var _inner: Array = []
var _shell: Array = []


## The stairwell of [param m] with the surfaces [param inner] and [param shell]; null for a house
## that stands as a whole or has no flights of stairs.
static func of(
	extras: Dictionary, m: InteriorModel, inner: Array, shell: Array
) -> InteriorStairwell:
	if m.floors < 2 or not extras.has(FLIGHTS) or not ClassDB.class_exists(NATIVE):
		return null
	var out := InteriorStairwell.new()
	out.high = m.floor_height
	for r: Dictionary in m.rooms():
		if str(r.get("typ", "")) == ROOM:
			var box := InteriorLights.room_box(r, m.floor_height)
			var one := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			out.ground = one if not out.ground.has_area() else out.ground.merge(one)
	if not out.ground.has_area():
		return null
	out.ground = out.ground.grow(WALL)
	out._inner = out._cut(inner)
	out._shell = out._cut(shell)
	return out


## Ground of the stairwell of [param m] with its walls and door frames, but not what stands beside.
static func walled(m: InteriorModel) -> Rect2:
	return Rect2() if m.stairwell == null else m.stairwell.ground.grow(FRAME - WALL)


func _cut(surfs: Array) -> Array:
	var lo := Vector3(ground.position.x, 0.0, ground.position.y)
	var hi := Vector3(ground.end.x, 0.0, ground.end.y)
	var out := []
	for surf: Array in surfs:
		var cut: Array = ClassDB.class_call_static(NATIVE, &"column", surf[0], lo, hi)
		if not cut.is_empty():
			out.append([cut, surf[1]])
	return out


## Adds the other floors to [param data] ([method InteriorModel.floor_data]) of [param m].
func add_to(data: Dictionary, m: InteriorModel) -> void:
	var index := int(data["etage"])
	var inner := _others(_inner, index)
	var shell := _others(_shell, index)
	if not inner.is_empty():
		(data["meshes"] as Array).append(InteriorMesh.to_mesh(inner))
	if not shell.is_empty():
		(data["huelle"] as Array).append(InteriorMesh.to_mesh(shell))
	var faces := InteriorCollision.faces_of([inner, shell], [], 0.0)
	if not faces.is_empty():
		(data["formen"] as Array).append(InteriorCollision.shape(faces))
	for level: int in [index - 1, index + 1]:
		if level >= 0 and level <= m.floors:  # the last one: the hut on the roof
			for side: float in [-1.0, 1.0]:  # of the wall between the flights
				(data["lichter"] as Array).append(_light(level, side, level == m.floors))
	var pieces: Array = data["einrichtung"]
	for g: Dictionary in m.pieces:
		if absi(int(g["e"]) - index) == 1:
			var xfs := (g["xfs"] as Array[Transform3D]).filter(_holds)
			if not xfs.is_empty():
				pieces.append(g.merged({"xfs": xfs}, true))


func _light(level: int, side: float, hut: bool) -> Dictionary:
	var mid := ground.get_center()
	var x := mid.x + side * ground.size.x / 4.0
	var pos := Vector3(x, level * high + FLOOR + LIGHT_HEIGHT, mid.y)
	var energy := HUT_ENERGY if hut else LIGHT_ENERGY
	return InteriorLights.one(pos, NeonPalette.LAMP_WARM, energy, LIGHT_RANGE)


func _holds(xf: Transform3D) -> bool:
	return ground.has_point(Vector2(xf.origin.x, xf.origin.z))


## What of [param surfs] lies below or above floor [param index].
func _others(surfs: Array, index: int) -> Array:
	var out := InteriorMesh.slice_surfaces(surfs, -FAR, index * high - SEAM)
	out.append_array(InteriorMesh.slice_surfaces(surfs, (index + 1) * high + SEAM, FAR))
	return out


## The floor that has to stand for a figure at height [param y] (model local) while
## [param now] stands.
func floor_for(y: float, now: int, floors: int) -> int:
	var above := (y - 0.3) / high
	if absf(above - now) < CHANGE:
		return now
	return clampi(roundi(above), 0, floors - 1)


## The floor [param room] has to load for a figure at [param world]; -1 if the right one stands.
static func level(room: InteriorRoom, world: Vector3) -> int:
	var well := room.model.stairwell
	if well == null:
		return -1
	var now := room.current_floor
	var to := well.floor_for(room.to_local(world).y, now, room.floors())
	return to if to != now else -1


## Shut doors of the stairwell on all other floors of [param m] below [param parent].
static func hang(m: InteriorModel, index: int, parent: Node3D) -> void:
	if m.stairwell == null:
		return
	for leaf: Dictionary in m.leaves:
		if int(leaf["etage"]) == index or not of_stairs(leaf):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = leaf["mesh"]
		mi.position = leaf["pos"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		InteriorLook.apply(mi)
		parent.add_child(mi)


## Whether [param leaf] ([method InteriorLeaves.read]) closes the stairwell: to a floor or the roof.
static func of_stairs(leaf: Dictionary) -> bool:
	return leaf["treppe"] or str(leaf["name"]).ends_with(InteriorLeaves.ROOF_DOOR)
