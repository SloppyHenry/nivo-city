class_name RideModel
extends RefCounted
## The models of the rides: which there are, and what of them moves. The city and the rooms draw
## only what stands still ([method strip]); [BigWheel] shows the rest.

const NATIVE := &"RidesNative"
const GROUP := "fahrgeschaefte/"
## Roots of everything that moves. The doors of the rooms stay: they belong to the house.
const MOVING: PackedStringArray = [
	"antrieb_01", "antrieb_01_mitte", "antrieb_01_fern", "mondrad_bedienung"
]
const BOOTHS := "mondrad_bewegt"
const ROOM_DOOR := "tuer_"

static var _plans: Dictionary = {}


## Model key -> measures (`native/rust/src/rides/rides.json`).
static func plans() -> Dictionary:
	if _plans.is_empty() and ClassDB.class_exists(NATIVE):
		_plans = JSON.parse_string(str(ClassDB.class_call_static(NATIVE, &"plans")))
	return _plans


static func known(key: String) -> bool:
	return key.begins_with(GROUP) and plans().has(key)


static func key_of(p: GlbPlacement) -> String:
	return WorksState.key_of(p)


static func vec(raw: Array) -> Vector3:
	return Vector3(raw[0], raw[1], raw[2])


## Takes everything that moves out of the model [param key]; other models stay as they are.
static func strip(key: String, root: Node3D) -> void:
	if not key.begins_with(GROUP):
		return
	for name: String in MOVING:
		var part := root.find_child(name, true, false)
		if part != null:
			part.get_parent().remove_child(part)
			part.free()
	var booths := root.find_child(BOOTHS, true, false)
	for part: Node in booths.get_children() if booths != null else []:
		if not part.name.begins_with(ROOM_DOOR):
			booths.remove_child(part)
			part.free()


## A copy of [param scene] with only what stands still of the model [param key].
static func standing(key: String, scene: PackedScene) -> Node3D:
	var root := scene.instantiate() as Node3D
	strip(key, root)
	return root


## A fresh copy of the whole model, null without its file.
static func open(key: String) -> Node3D:
	if not ResourceLoader.exists(BuildingAssets.path(key)):
		return null
	return (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
