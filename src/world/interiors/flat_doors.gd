class_name FlatDoors
extends RefCounted
## The apartment doors of a building floor, the same for authored towers (rooms with an
## `einheit` from the model) and generated houses (Rust `layout.rs` units). Every
## door has a fixed number, so an apartment keeps its address `<house>#<floor>.<nr>`.
## Also builds the visible door leaves with their number plates.

const LEAF_HEIGHT := 2.15
const LEAF_THICK := 0.05
const UNITS := "res://resources/interiors/einheiten.json"
## Most storeys of a house plan.
const HOUSE_LEVELS := 6

## Listed as homes in the catalog but businesses: never sold as a home.
const NOT_HOMES: Array[String] = ["motel", "jazzclub", "plattenladen", "huette_laden"]

static var _units: Dictionary = {}


## Doors of floor [param floor_index] of [param m]: {nr, pos (local, y 0), rein, breite, tiefe}.
static func of(m: InteriorModel, floor_index: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if m == null or floor_index < 1:
		return out
	if m is InteriorGeneratedModel and not m is InteriorFlatModel:
		for d: Variant in (m as InteriorGeneratedModel).units(floor_index):
			out.append(d as Dictionary)
		return out
	var doors := HomeDoors.unit_doors(m, floor_index)
	doors.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return str(a["einheit"]) < str(b["einheit"])
	)
	for i: int in doors.size():
		var d := doors[i].duplicate()
		d["nr"] = i + 1
		out.append(d)
	return out


## A house that is bought and rented whole: a plain home, entered at its street door.
static func is_house(entry: Dictionary, model_key := "") -> bool:
	return (
		not NOT_HOMES.has(model_key.get_file())
		and str(entry.get("art", "")) == "wohnhaus"
		and bool(entry.get("ganz", false))
		and str(entry.get("moebel", "")).is_empty()
		and not bool(entry.get("instanz", false))
	)


## Storeys of the house [param model_key] from `einheiten.json`; 0 if it is no house.
static func house_levels(model_key: String) -> int:
	if _units.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(UNITS))
		_units = data if data is Dictionary else {"": []}
	var counts: Variant = _units.get(model_key)
	if counts is Array and (counts as Array).size() == 1 and int(counts[0]) < 0:
		return -int(counts[0])
	return 0


static func address(house_id: String, floor_index: int, nr: int) -> String:
	return "%s#%d.%d" % [house_id, floor_index, nr]


## Floor and number of [param flat_address] ("…#7.2" -> Vector2i(7, 2)).
static func unit_of(flat_address: String) -> Vector2i:
	var unit := flat_address.get_slice("#", 1).split(".")
	return Vector2i(int(unit[0]), int(unit[1])) if unit.size() == 2 else Vector2i.ZERO


## Door [d] nearest to local point [p] within [reach] (xz), {} if none.
static func nearest(doors: Array[Dictionary], p: Vector3, reach: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := reach
	for d: Dictionary in doors:
		var at: Vector3 = d["pos"]
		var dist := Vector2(at.x - p.x, at.z - p.z).length()
		if dist <= best_d:
			best_d = dist
			best = d
	return best


## A closed door leaf [param width] wide at [param pos] (floor point in the opening),
## opening along [param inward], with the number plate [param label] outside.
static func leaf(
	pos: Vector3, inward: Vector3, width: float, label: String, plate: Color
) -> Node3D:
	var root := Node3D.new()
	root.name = "Tuer_" + label.replace(".", "_")
	root.position = pos
	root.rotation.y = atan2(inward.x, inward.z)
	var hinge := Node3D.new()
	hinge.name = "Angel"
	hinge.position = Vector3(-width * 0.5, 0, 0)
	root.add_child(hinge)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.TREE_TRUNK
	mat.roughness = 0.7
	var box := BoxMesh.new()
	box.size = Vector3(width - 0.04, LEAF_HEIGHT, LEAF_THICK)
	box.material = mat
	var slab := MeshInstance3D.new()
	slab.mesh = box
	slab.position = Vector3(width * 0.5, LEAF_HEIGHT * 0.5, 0)
	hinge.add_child(slab)
	var sphere := SphereMesh.new()
	sphere.radius = 0.035
	sphere.height = 0.07
	sphere.material = mat
	var knob := MeshInstance3D.new()
	knob.mesh = sphere
	knob.position = Vector3(width - 0.12, 1.0, -LEAF_THICK)
	hinge.add_child(knob)
	if label.is_empty():  # the inner leaf stays shut: the camera must not look out into nothing
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(width + 0.2, LEAF_HEIGHT + 0.3, 0.12)
		shape.shape = b
		shape.position = Vector3(0, LEAF_HEIGHT * 0.5, -0.08)
		body.add_child(shape)
		root.add_child(body)
	else:
		var text := Label3D.new()
		text.text = label
		text.font_size = 40
		text.pixel_size = 0.004
		text.modulate = plate
		text.outline_modulate = NeonPalette.NIGHT_SKY
		text.position = Vector3(0, 1.75, -LEAF_THICK - 0.01)
		text.rotation.y = PI
		root.add_child(text)
	return root


## Swings [param leaf_node] open into the apartment (or shut).
static func swing(leaf_node: Node3D, open: bool) -> Tween:
	var hinge := leaf_node.get_node("Angel") as Node3D
	var tw := leaf_node.create_tween()
	tw.tween_property(hinge, "rotation:y", -PI * 0.5 if open else 0.0, 0.35)
	return tw
