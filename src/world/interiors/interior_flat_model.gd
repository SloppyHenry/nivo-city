class_name InteriorFlatModel
extends InteriorGeneratedModel
## One apartment of a building, generated from its address in Rust
## ([code]InteriorPlanNative.flat[/code], `interior/grundriss.rs`). Local frame: entrance
## door in the front wall at z = 0 (outward -z), the windows at the back.

const FLAT_FILL := 1.6
const FLAT_REACH := 9.5
## Role of the ceiling slab (`layout::CEILING`); kept apart so the furnishing editor can hide it.
const ROLE_CEILING := 2
## Floor and ceiling slab of a storey together (m); the rest is the height of own walls.
const SLABS := 0.35
## Surfaces that take the wallpaper and floor of [HomeFurnishing]: material name -> part.
const SURFACE_ROLES := {"erzeugt_0": "boden", "erzeugt_1": "wand", "erzeugt_4": "wand"}

var plan: Dictionary = {}


## Catalog entry for apartment [param address], at least [param min_size] (width, depth) big.
static func entry_for(address: String, min_size: Vector2) -> Dictionary:
	var p := plan_of(address, min_size)
	var door := Vector3(float(p.get("door_x", 0.0)), 0.0, 0.0)
	return {
		"art": "wohnung",
		"adresse": address,
		"min": min_size,
		"erzeugt": true,
		"rect": Rect2(),
		"etagen": 1,
		"ganz": true,
		"instanz": true,
		"stock_start": 0,
		"moebel": "",
		"tueren": [{"name": "wohnung", "pos": door, "richtung": Vector3.FORWARD, "tiefe": 0.0}],
	}


## The plan from Rust; {} without the library or for a bad address.
static func plan_of(address: String, min_size: Vector2) -> Dictionary:
	if not ClassDB.class_exists(NATIVE):
		return {}
	return ClassDB.class_call_static(NATIVE, &"flat", address, min_size)


static func for_flat(model_key: String, catalog_entry: Dictionary) -> InteriorFlatModel:
	var m := InteriorFlatModel.new()
	m.key = model_key
	m.entry = catalog_entry
	m.plan = plan_of(str(catalog_entry["adresse"]), catalog_entry["min"])
	var size: Vector3 = m.plan.get("size", Vector3(6, 3, 6))
	m.floors = 1
	m.floor_height = size.y
	m.bounds = AABB(Vector3.ZERO, size)
	m.inside = m.bounds
	var storey := float(m.plan.get("ebene", size.y))
	m.room_meta = {"lichtrollen": SURFACE_ROLES, "hoehe_raum_m": storey - SLABS}
	return m


func floor_y(_index: int) -> float:
	return 0.25


func floor_data(_index: int, _with_shell: bool) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var corners: PackedVector3Array = plan.get("blocks", PackedVector3Array())
	var roles: PackedInt32Array = plan.get("roles", PackedInt32Array())
	var by_role := {}
	var faces := PackedVector3Array()
	for i: int in roles.size():
		var surface: Array = by_role.get_or_add(
			roles[i], [PackedVector3Array(), PackedVector3Array()]
		)
		var verts: PackedVector3Array = surface[0]
		var normals: PackedVector3Array = surface[1]
		InteriorBoxes.add(corners[i * 2], corners[i * 2 + 1], verts, normals)
		surface[0] = verts
		surface[1] = normals
		faces.append_array(InteriorBoxes.faces(corners[i * 2], corners[i * 2 + 1]))
	var ceiling := {}
	if by_role.has(ROLE_CEILING):
		ceiling[ROLE_CEILING] = by_role[ROLE_CEILING]
		by_role.erase(ROLE_CEILING)
	var lights: Array[Dictionary] = []
	for p: Vector3 in plan.get("lights", PackedVector3Array()):
		lights.append(
			{"pos": p, "farbe": NeonPalette.LAMP_WARM, "energie": FLAT_FILL, "weite": FLAT_REACH}
		)
	return {
		"etage": 0,
		"meshes": [_mesh(by_role)] as Array[ArrayMesh],
		"huelle": [] as Array[ArrayMesh],
		"decke": [_mesh(ceiling)] as Array[ArrayMesh] if not ceiling.is_empty() else [],
		"formen": [InteriorCollision.shape(faces)] as Array[Shape3D],
		"lichter": lights,
		"moebel": [],
		"dreiecke": faces.size() / 3,
		"waende": RoomOccluder.walls([_surfaces(by_role)], []),
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0,
	}


func size_y() -> float:
	return (plan.get("size", Vector3(6, 3, 6)) as Vector3).y


## Room under local point [p] on its storey ("" outside every room).
func room_name(p: Vector3) -> String:
	var level := floori(p.y / maxf(float(plan.get("ebene", size_y())), 0.1))
	for r: Dictionary in plan.get("rooms", []):
		if int(r.get("ebene", 0)) != level:
			continue
		if (r["rect"] as Rect2).has_point(Vector2(p.x, p.z)):
			return str(r["name"])
	return ""
