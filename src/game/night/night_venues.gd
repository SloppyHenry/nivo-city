class_name NightVenues
extends RefCounted
## The pubs, bars and clubs of a city with their stands, built from the placements the same
## way on the server and on every client. The rules are in Rust (`NightlifeNative`).

const NATIVE := &"NightlifeNative"


## One house: where it stands, its stands and who is there now.
class Venue:
	extends RefCounted
	var id := ""
	var model := ""
	var xf := Transform3D.IDENTITY
	var at := Vector2.ZERO
	## {art, innen, pos (model space, feet), rot (degrees), clips, frei (for players)}.
	var stands: Array = []
	## Radius around [member at] that covers all stands (m).
	var reach := 0.0

	## Feet of a figure at stand [param i] in the world.
	func spot(i: int) -> Vector3:
		return xf * (stands[i]["pos"] as Vector3)

	## Facing of a figure there ([member AvatarController.yaw]).
	func yaw(i: int) -> float:
		return wrapf(xf.basis.get_euler().y + deg_to_rad(float(stands[i]["rot"])) + PI, -PI, PI)

	## How full it is at [param hours], 0 = closed.
	func open(hours: float) -> float:
		return ClassDB.class_call_static(NATIVE, &"open", model, hours)

	## The people there, four numbers each: stand, person, clip, seconds it has run.
	func guests(
		seconds: float, hours: float, rain: float, taken: PackedInt32Array
	) -> PackedFloat32Array:
		return ClassDB.class_call_static(NATIVE, &"guests", model, at, seconds, hours, rain, taken)

	## What a player at stand [param i] does: clip and seconds it has run.
	func act(i: int, seconds: float) -> PackedFloat32Array:
		return ClassDB.class_call_static(NATIVE, &"act", model, at, i, seconds)


static var _stands: Dictionary[String, Array] = {}
static var _clips := PackedStringArray()

var list: Array[Venue] = []
var _by_id: Dictionary[String, Venue] = {}


static func of(buildings: Array[GlbPlacement]) -> NightVenues:
	var out := NightVenues.new()
	if not ClassDB.class_exists(NATIVE):
		return out
	for b: GlbPlacement in buildings:
		out.add(b.group + "/" + b.model, b.transform)
	return out


## Takes in the house [param model] at [param xf] if it has stands.
func add(model: String, xf: Transform3D) -> void:
	if not (model.begins_with(NightlifeModels.GROUP + "/") or model == PartyShip.MODEL):
		return
	var v := Venue.new()
	v.model = model
	v.xf = xf
	v.id = InteriorGame.site_id(model, xf)
	v.at = Vector2(xf.origin.x, xf.origin.z)
	v.stands = stands_of(model)
	for s: Dictionary in v.stands:
		var p: Vector3 = s["pos"]
		v.reach = maxf(v.reach, Vector2(p.x, p.z).length())
	list.append(v)
	_by_id[v.id] = v


func venue(id: String) -> Venue:
	return _by_id.get(id)


## Rain or snow (0..1) of [param weather]: people stay inside in both.
static func wet(weather: Dictionary) -> float:
	return maxf(float(weather.get("regen", 0.0)), float(weather.get("schnee", 0.0)))


static func stands_of(model: String) -> Array:
	if not _stands.has(model):
		_stands[model] = ClassDB.class_call_static(NATIVE, &"stands", model)
	return _stands[model]


## Name of clip number [param i] in the lists of [method Venue.guests].
static func clip_name(i: int) -> String:
	if _clips.is_empty():
		_clips = ClassDB.class_call_static(NATIVE, &"clips")
	return _clips[i] if i >= 0 and i < _clips.size() else ""
