class_name StoreCabin
extends RefCounted
## The fitting room: the figure stands before the mirror ([HomeMirror]) and wears what it
## carries, one piece after the other or all at once. Only a picture for this player; buying
## happens at the till.

## Glass on the back wall and its lower edge above the floor (m).
const MIRROR := Vector2(0.58, 1.5)
const MIRROR_Y := 0.3
const NOTHING := "Eigene Kleidung"
const ALL := "Alles zusammen"

## What can be shown now: [[label, ids]].
var looks: Array[Array] = []
var chosen := 0
var _kind := ""
var _av: AvatarController
var _own: Dictionary = {}


## The mirrors of all fitting rooms of [param plan] below [param holder].
static func hang_mirrors(plan: Dictionary, holder: Node3D) -> void:
	var deep := 0.0
	for m: Dictionary in plan["moebel"]:
		if str(m["form"]) == "kabine":
			deep = float(m["t"])
	for k: Array in plan["kabinen"]:
		var walls: Array[String] = ["+z", "+x", "-z", "-x"]
		var wall := walls[posmod(roundi(float(k[2]) / 90.0), 4)]
		var back := -HomeMirror.wall_normal(wall) * (deep * 0.5 - 0.045)
		var def := {
			"breite": MIRROR.x / HomeMirror.GLASS,
			"hoehe": MIRROR.y / HomeMirror.GLASS,
			"tiefe": 0.0
		}
		var y := float(plan["boden"]) + MIRROR_Y - (float(def["hoehe"]) - MIRROR.y) * 0.5
		var at := {"x": float(k[0]) + back.x, "y": y, "z": float(k[1]) + back.z, "wand": wall}
		HomeMirror.attach(holder, at, def)


## Where the figure stands in fitting room [param i] of [param shop] (world), looking at the
## mirror.
static func stand_at(shop: StoreView, i: int) -> Transform3D:
	var k: Array = shop.plan["kabinen"][i]
	# Figures look towards +Z: with the angle of the room itself that is its back wall.
	var at := StoreMesh.placed(float(k[0]), float(shop.plan["boden"]), float(k[1]), float(k[2]))
	return shop.global_transform * at


## [param av] stands still at [param at]; [param wares] (catalog entries) of [param shop] can
## be put on.
func enter(
	av: AvatarController, at: Transform3D, own: Dictionary, shop: StoreView, wares: Array
) -> void:
	_av = av
	_own = own
	_kind = str(shop.kind["id"])
	av.place(Vector2(at.origin.x, at.origin.z), at.basis.get_euler().y)
	av.set_physics_process(false)
	# Turned to the open curtain: the look from the front, its back in the mirror.
	av.rotation.y += PI
	looks = []
	var all := PackedStringArray()
	for w: Dictionary in wares:
		var id := str(w["id"])
		if str(w.get("art", "")) != "kleidung" or all.has(id):
			continue
		all.append(id)
		looks.append([str(w["name"]), PackedStringArray([id])])
	if all.size() > 1:
		looks.append([ALL, all])
	looks.append([NOTHING, PackedStringArray()])
	show_look(0)


## Puts on look [param i] (wraps around).
func show_look(i: int) -> void:
	chosen = posmod(i, looks.size())
	var ids: PackedStringArray = looks[chosen][1]
	var look := {} if ids.is_empty() else StoreRules.try_on(_kind, _own, ids)
	_wear(look if not look.is_empty() else _own)


func label() -> String:
	return "%s (%d/%d)" % [looks[chosen][0], chosen + 1, looks.size()] if active() else ""


func active() -> bool:
	return is_instance_valid(_av) and not looks.is_empty()


## The own clothes again.
func leave() -> void:
	if active():
		_wear(_own)
		_av.set_physics_process(true)
	looks = []


func _wear(profile: Dictionary) -> void:
	if _av.body != null:
		_av.body.apply(AvatarProfile.config(profile))
