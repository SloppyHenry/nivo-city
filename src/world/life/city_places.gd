class_name CityPlaces
extends RefCounted
## Gathers what stands in the city for the crowd sim: every building and every piece of
## street furniture as model name plus position and facing. Which of them people stop
## by (shops, pubs, benches …) the crowd sim decides in Rust from the name ([method HouseKind.named]).

## Doorstep beside the doorway (m past its edge) and out from the facade (m, past step
## and canopy; the crowd sim adds its own 0.9 m).
const DOORSTEP_SIDE := 1.0
const DOORSTEP_OUT := 0.8

## Time per call of [method go_on] (µs).
const STEP_US := 5000

var _models := PackedStringArray()
var _data := PackedFloat32Array()
var _sight := SightBlockers.new()
var _buildings: Array[GlbPlacement] = []
var _furniture: Array[StreetFurniturePlanner.FurnitureSpec] = []
var _next := 0


## Model names, `x, z, facing x, facing z` per model and the [SightBlockers]. For
## buildings the "facing" is the way from the middle of the footprint to the entrance
## (from the model's entrance data, else the middle of the front facade, model −Z); the
## crowd sim puts a doorstep there.
static func collect(
	buildings: Array[GlbPlacement], furniture: Array[StreetFurniturePlanner.FurnitureSpec]
) -> Array:
	var all := CityPlaces.new()
	all.start(buildings, furniture)
	while all.go_on():
		pass
	return all.result()


## The same in steps: this, then [method go_on] as long as it returns true, then
## [method result].
func start(
	buildings: Array[GlbPlacement], furniture: Array[StreetFurniturePlanner.FurnitureSpec]
) -> void:
	_buildings = buildings
	_furniture = furniture


## Goes on for [constant STEP_US]; true while something is left.
func go_on() -> bool:
	var t0 := Time.get_ticks_usec()
	while _next < _buildings.size():
		var b := _buildings[_next]
		var at := _center(b)
		var front := _front(b, at)
		_models.append(HouseKind.named(b))
		_data.append_array([at.x, at.y, front.x, front.y])
		_sight.add_building(b)
		_next += 1
		if Time.get_ticks_usec() - t0 >= STEP_US:
			return true
	for f: StreetFurniturePlanner.FurnitureSpec in _furniture:
		_models.append(f.prop)
		_data.append_array([f.position.x, f.position.z, f.facing.x, f.facing.z])
	return false


func result() -> Array:
	return [_models, _data, _sight]


## Middle of the footprint (xz), else the model origin.
static func _center(b: GlbPlacement) -> Vector2:
	if b.footprint.is_empty():
		return Vector2(b.transform.origin.x, b.transform.origin.z)
	var sum := Vector2.ZERO
	for p: Vector2 in b.footprint:
		sum += p
	return sum / b.footprint.size()


## From [param at] (middle of the footprint) to the entrance (xz); without entrance data
## to the middle of the front facade; zero without a footprint either.
static func _front(b: GlbPlacement, at: Vector2) -> Vector2:
	var key := b.group + "/" + b.model
	if BuildingAssets.exists(key):
		var ents := BuildingAssets.entrances(key)
		var width := 0.0
		for w: Dictionary in ents:
			width = maxf(width, w["width"] as float)
		for e: Dictionary in ents:
			# Beside the doorway and past step and canopy, so nobody lingers in the
			# door (revolving drum, side doors) or sinks into the raised step.
			var out: Vector2 = e["dir"]
			var off := out * DOORSTEP_OUT
			off += Vector2(-out.y, out.x) * (width * 0.5 + DOORSTEP_SIDE)
			var door: Vector3 = b.transform * ((e["pos"] as Vector3) + Vector3(off.x, 0.0, off.y))
			return Vector2(door.x, door.z) - at
	if b.footprint.is_empty():
		return Vector2.ZERO
	var fwd := Vector2(-b.transform.basis.z.x, -b.transform.basis.z.z)
	if fwd.length_squared() < 1e-6:
		return Vector2.ZERO
	fwd = fwd.normalized()
	var depth := 0.0
	for p: Vector2 in b.footprint:
		depth = maxf(depth, (p - at).dot(fwd))
	return fwd * depth


## Lamps and the street trees in [param kit] (xz) the dogs can mark.
static func dog_posts(lamps: LampLayout, kit: Array[GlbPlacement]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector3 in lamps.positions:
		out.append(Vector2(p.x, p.z))
	for t: GlbPlacement in kit:
		if t.area_name == StreetTreePlanner.AREA:
			out.append(Vector2(t.transform.origin.x, t.transform.origin.z))
	return out
