class_name SolidWorld
extends RefCounted
## Everything solid in the city in one Rust grid ([code]SolidGridNative[/code]): buildings,
## lamps, traffic lights, trunks, street and park furniture, fences, bridge edges and tunnel
## walls. The figure walks against it, the player's car runs into it, people and sliding
## wrecks get it as points ([method points]). The dedicated server builds the same.

const NATIVE := &"SolidGridNative"
## Body radius of a figure against buildings and against everything else (m).
const RADII := Vector2(AvatarController.RADIUS, 0.3)
## Half thickness (m) of fences, railings and tunnel walls.
const THIN := 0.08
const LAMP_KEYS: Array[String] = [
	"strasse/strassenlaterne",
	"strasse/doppellaterne",
	"strasse/laterne_alt",
	"strasse/laterne_kasten",
]

var _grid: RefCounted = null


## null without the Rust library (then only buildings and cars block, as in GDScript).
static func create() -> SolidWorld:
	if not ClassDB.class_exists(NATIVE):
		return null
	var out := SolidWorld.new()
	out.clear()
	return out


## Empty again; figure and car keep their reference when the city is rebuilt.
func clear() -> void:
	_grid = ClassDB.instantiate(NATIVE) as RefCounted


## The grid itself for other Rust classes ([BoatPhysics]).
func native() -> RefCounted:
	return _grid


## Buildings block with their footprint, street models with their outline ([SolidShapes]).
func add_placed(placed: Array[GlbPlacement]) -> void:
	var by_key: Dictionary[String, Array] = {}
	for p: GlbPlacement in placed:
		var key := p.group + "/" + p.model
		if SolidShapes.wanted(key):
			if not by_key.has(key):
				by_key[key] = [] as Array[Transform3D]
			by_key[key].append(p.transform)
		elif p.footprint.size() >= 3 and not SolidShapes.SOFT.has(p.group):
			_grid.call(&"add_building", p.footprint)
	for key: String in by_key:
		add_models(key, by_key[key] as Array[Transform3D])


## Copies of the street model [param key] at [param at].
func add_models(key: String, at: Array[Transform3D]) -> void:
	var shape := SolidShapes.of(key)
	if not shape.is_empty() and not at.is_empty():
		_grid.call(&"add_models", shape.slice(1), shape[0], at)


func add_lamps(layout: LampLayout) -> void:
	for kind: int in LAMP_KEYS.size():
		add_models(LAMP_KEYS[kind], lamps_of(layout, kind))


## Placements of the lamps of [param kind].
static func lamps_of(layout: LampLayout, kind: int) -> Array[Transform3D]:
	var at: Array[Transform3D] = []
	for i: int in layout.count():
		if layout.kinds[i] == kind:
			at.append(StreetLampAssets.glb_placement(layout.positions[i], layout.facings[i]))
	return at


## Where the poles of all lamps stand.
static func poles(layout: LampLayout) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for kind: int in LAMP_KEYS.size():
		var pole := SolidShapes.middle(LAMP_KEYS[kind])
		for at: Transform3D in lamps_of(layout, kind):
			out.append(at * pole)
	return out


func add_lights(layout: TrafficLayout) -> void:
	var cars: Array[Transform3D] = []
	for k: int in layout.vehicle_count():
		cars.append(
			TrafficLightAssets.glb_placement(layout.vehicle_positions[k], -layout.vehicle_dirs[k])
		)
	add_models("strasse/ampel", cars)
	var walkers: Array[Transform3D] = []
	for m: int in layout.ped_count():
		walkers.append(
			TrafficLightAssets.glb_placement(layout.ped_positions[m], layout.ped_facings[m])
		)
	add_models("strasse/fussgaengerampel", walkers)


func add_furniture(specs: Array[StreetFurniturePlanner.FurnitureSpec]) -> void:
	var by_prop: Dictionary[String, Array] = {}
	for s: StreetFurniturePlanner.FurnitureSpec in specs:
		if not by_prop.has(s.prop):
			by_prop[s.prop] = [] as Array[Transform3D]
		by_prop[s.prop].append(StreetFurniture._placement(s.position, s.facing))
	for prop: String in by_prop:
		add_models("strasse/" + prop, by_prop[prop] as Array[Transform3D])


## Industry fences ([IndustryFence]) on [param ground].
func add_fences(lines: Array[PackedVector2Array], ground: GroundHeight) -> void:
	for line: PackedVector2Array in lines:
		var pts := PackedVector3Array()
		for i: int in line.size():
			var p := line[i]
			if i > 0 and i < line.size() - 1:
				var last := Vector2(pts[-1].x, pts[-1].z)
				var straight := absf((p - last).normalized().cross((line[i + 1] - p).normalized()))
				if straight < 0.001 and p.distance_to(last) < StreetSolids.STEP:
					continue
			pts.append(Vector3(p.x, ground.height_at(p.x, p.y), p.y))
		add_line(pts, IndustryFence.HEIGHT)


## Fence, railing or wall along [param pts], [param top] m high.
func add_line(pts: PackedVector3Array, top: float, half: float = THIN) -> void:
	_grid.call(&"add_line", pts, half, top)


## Way of a figure from [param from] to [param to] with its feet at [param y]; [param boxes]:
## cars near by as Vector3(x, z, yaw).
func walk(from: Vector2, to: Vector2, y: float, boxes: PackedVector3Array) -> Vector2:
	return _grid.call(&"walk", from, to, y, RADII, boxes)


## [param at] or the nearest place where a figure fits and can walk away.
func free_spot(at: Vector2, y: float, boxes := PackedVector3Array()) -> Vector2:
	return _grid.call(&"free_spot", at, y, RADII, boxes)


func is_open(at: Vector2, y: float, boxes := PackedVector3Array()) -> bool:
	return _grid.call(&"is_open", at, y, RADII, boxes)


## Where somebody gets out of the car at [param pose] (x, z, yaw) with half size [param half],
## usually [param side] m beside it; [param boxes]: the other cars near by.
func exit_spot(
	pose: Vector3, half: Vector2, side: float, y: float, boxes: PackedVector3Array
) -> Vector2:
	return _grid.call(&"exit_spot", pose, half, side, y, RADII, boxes)


## What the car at [param pose] runs into: way out (xz), direction out of the thing and
## touching point (x, z each); empty if it is free.
func bump(pose: Vector3, half: Vector2, y: float) -> PackedFloat32Array:
	return _grid.call(&"bump", pose, half, y)


## Points (x, z, radius) of all things except long lines, for people and sliding wrecks.
func points() -> PackedVector3Array:
	return _grid.call(&"points")


## Number of outline pieces without buildings.
func count() -> int:
	return _grid.call(&"count")
