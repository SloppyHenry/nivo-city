class_name CityPlaces
extends RefCounted
## Gathers what stands in the city for the crowd sim: every building and every piece of
## street furniture as model name plus position and facing. Which of them people stop
## by (shops, pubs, benches …) the crowd sim decides in Rust from the model name.


## Model names and `x, z, facing x, facing z` per model.
static func collect(
	buildings: Array[GlbPlacement], furniture: Array[StreetFurniturePlanner.FurnitureSpec]
) -> Array:
	var models := PackedStringArray()
	var data := PackedFloat32Array()
	for b: GlbPlacement in buildings:
		var at := _center(b)
		models.append(b.group + "/" + b.model)
		data.append_array([at.x, at.y, 0.0, 0.0])
	for f: StreetFurniturePlanner.FurnitureSpec in furniture:
		models.append(f.prop)
		data.append_array([f.position.x, f.position.z, f.facing.x, f.facing.z])
	return [models, data]


## Middle of the footprint (xz), else the model origin.
static func _center(b: GlbPlacement) -> Vector2:
	if b.footprint.is_empty():
		return Vector2(b.transform.origin.x, b.transform.origin.z)
	var sum := Vector2.ZERO
	for p: Vector2 in b.footprint:
		sum += p
	return sum / b.footprint.size()
