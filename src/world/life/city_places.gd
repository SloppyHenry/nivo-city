class_name CityPlaces
extends RefCounted
## Gathers what stands in the city for the crowd sim: every building and every piece of
## street furniture as model name plus position and facing. Which of them people stop
## by (shops, pubs, benches …) the crowd sim decides in Rust from the model name.

## Doorstep beside the doorway (m past its edge) and out from the facade (m, past step
## and canopy; the crowd sim adds its own 0.9 m).
const DOORSTEP_SIDE := 1.0
const DOORSTEP_OUT := 0.8


## Model names, `x, z, facing x, facing z` per model and the [SightBlockers]. For
## buildings the "facing" is the way from the middle of the footprint to the entrance
## (from the model's entrance data, else the middle of the front facade, model −Z); the
## crowd sim puts a doorstep there.
static func collect(
	buildings: Array[GlbPlacement], furniture: Array[StreetFurniturePlanner.FurnitureSpec]
) -> Array:
	var models := PackedStringArray()
	var data := PackedFloat32Array()
	for b: GlbPlacement in buildings:
		var at := _center(b)
		var front := _front(b, at)
		models.append(b.group + "/" + b.model)
		data.append_array([at.x, at.y, front.x, front.y])
	for f: StreetFurniturePlanner.FurnitureSpec in furniture:
		models.append(f.prop)
		data.append_array([f.position.x, f.position.z, f.facing.x, f.facing.z])
	return [models, data, SightBlockers.build(buildings)]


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
