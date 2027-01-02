class_name NightVenues
extends RefCounted
## The pubs, bars and clubs of a city with their stands, built from the placements the same
## way on the server and on every client. The rules are in Rust (`NightlifeNative`). Ordinary
## houses with chairs and beds ([HouseSeats]) belong to it too.

const NATIVE := &"NightlifeNative"


## One house: where it stands, its stands and who is there now.
class Venue:
	extends RefCounted
	var id := ""
	var model := ""
	var xf := Transform3D.IDENTITY
	## Source placement when built from the city (stays in sync after terrain lifts).
	var placement: GlbPlacement = null
	## Height of a piece without placement that follows the ground later ([StreetSeats]).
	var height := Callable()
	var at := Vector2.ZERO
	## {art, innen, pos (model space, feet), rot (degrees), hoehe, clips, frei, privat, polster}.
	var stands: Array = []
	## Radius around [member at] that covers all stands (m).
	var reach := 0.0

	## Current world transform of this venue (follows terrain lifts of [member placement]).
	func current_xf() -> Transform3D:
		if placement != null:
			return placement.transform
		var now := xf
		if height.is_valid():
			now.origin.y = height.call()
		return now

	## Feet of a figure at stand [param i] in the world.
	func spot(i: int) -> Vector3:
		return current_xf() * (stands[i]["pos"] as Vector3)

	## Facing of a figure there ([member AvatarController.yaw]).
	func yaw(i: int) -> float:
		var t := current_xf()
		return wrapf(t.basis.get_euler().y + deg_to_rad(float(stands[i]["rot"])) + PI, -PI, PI)

	## How much further off (m) than others stand [param i] can be taken: wide beds, sofas
	## and chairs tucked under tables.
	func slack(i: int) -> float:
		if lies(i):
			return NightUse.MAX_SLACK
		return NightUse.SOFA_SLACK if str(stands[i]["art"]) in ["sofa", "sitz"] else 0.0

	## Whether stand [param i] has a cushion or mattress the figure rests on.
	func on_cushion(i: int) -> bool:
		return stands[i].has("polster")

	## Whether stand [param i] is a bed.
	func lies(i: int) -> bool:
		return on_cushion(i) and str(stands[i]["art"]) == BuildingPlaces.BED

	## Whether stand [param i] is a cinema seat, whose clip rests on the cushion by itself.
	func reclines(i: int) -> bool:
		return on_cushion(i) and str(stands[i]["art"]) == BuildingPlaces.RECLINED

	## Whether stand [param i] belongs to a flat.
	func in_flat(i: int) -> bool:
		return bool(stands[i].get("privat", false))

	## Stands that may be close to [param _here] (model space); by default all.
	func around(_here: Vector3) -> PackedInt32Array:
		return PackedInt32Array(range(stands.size()))

	## How full it is at [param hours], 0 = closed.
	func open(hours: float) -> float:
		return ClassDB.class_call_static(NATIVE, &"open", model, hours)

	## The people there, four numbers each: stand, person, clip, seconds it has run.
	func guests(
		seconds: float, hours: float, rain: float, taken: PackedInt32Array
	) -> PackedFloat32Array:
		return ClassDB.class_call_static(NATIVE, &"guests", model, at, seconds, hours, rain, taken)

	## Where the figure [param body] of a player at stand [param i] is, in the world.
	func place(i: int, body: Avatar, clip := &"") -> Transform3D:
		var t := current_xf()
		if on_cushion(i):
			var at_rest := Transform3D(
				Basis(Vector3.UP, yaw(i)), t * (stands[i]["polster"] as Vector3)
			)
			if reclines(i):
				return at_rest.scaled_local(body.global_basis.get_scale())
			return at_rest * (HomeUseLook.lying(body) if lies(i) else HomeUseLook.sitting(body))
		var turn := Basis(Vector3.UP, yaw(i)).scaled(body.global_basis.get_scale())
		var seat_h := float(stands[i].get("hoehe", 0.0))
		if seat_h > 0.0 and body != null:
			var foot: Vector3 = stands[i]["pos"]
			var use_clip: StringName = clip if not clip.is_empty() else StringName(AvatarMotion.SIT)
			var off := SitFit.offset_for(body, use_clip, seat_h - foot.y)
			return Transform3D(turn, spot(i) + Basis(Vector3.UP, yaw(i)) * off)
		return Transform3D(turn, spot(i))

	## What a player at stand [param i] does: clip and seconds it has run.
	func act(i: int, seconds: float) -> PackedFloat32Array:
		return ClassDB.class_call_static(NATIVE, &"act", model, at, i, seconds)


static var _stands: Dictionary[String, Array] = {}
static var _clips := PackedStringArray()

## Edge (m) of the squares in which [method near] looks up the houses.
const SQUARE := 64.0

var list: Array[Venue] = []
var _squares: Dictionary[Vector2i, Array] = {}
var _by_id: Dictionary[String, Venue] = {}


static func of(buildings: Array[GlbPlacement]) -> NightVenues:
	var out := NightVenues.new()
	if not ClassDB.class_exists(NATIVE):
		return out
	for b: GlbPlacement in buildings:
		out.add(b.group + "/" + b.model, b.transform, b)
	return out


## Takes in the house [param model] at [param xf] if it has stands.
func add(model: String, xf: Transform3D, placement: GlbPlacement = null) -> void:
	var night := model.begins_with(NightlifeModels.GROUP + "/") or model == PartyShip.MODEL
	var key := StoreRefit.named(placement) if placement != null else model
	if not night and BuildingPlaces.seats(model).is_empty() and StoreRefit.seats(key).is_empty():
		return
	var v := Venue.new() if night else HouseSeats.new()
	v.model = model
	v.xf = xf
	v.placement = placement
	v.id = InteriorGame.site_id(model, xf)
	if _by_id.has(v.id):
		return  # park pieces are listed with the houses and with the kit
	v.at = Vector2(xf.origin.x, xf.origin.z)
	v.stands = stands_of(model) if night else HouseSeats.stands_of(key)
	for s: Dictionary in v.stands:
		var p: Vector3 = s["pos"]
		v.reach = maxf(v.reach, Vector2(p.x, p.z).length())
	list.append(v)
	_by_id[v.id] = v
	var lo := Vector2i(((v.at - Vector2(v.reach, v.reach)) / SQUARE).floor())
	var hi := Vector2i(((v.at + Vector2(v.reach, v.reach)) / SQUARE).floor())
	for x: int in range(lo.x, hi.x + 1):
		for y: int in range(lo.y, hi.y + 1):
			_squares.get_or_add(Vector2i(x, y), []).append(v)


## The houses with a stand within [param radius] m of [param p] at most.
func near(p: Vector2, radius: float) -> Array[Venue]:
	var out: Array[Venue] = []
	var lo := Vector2i(((p - Vector2(radius, radius)) / SQUARE).floor())
	var hi := Vector2i(((p + Vector2(radius, radius)) / SQUARE).floor())
	for x: int in range(lo.x, hi.x + 1):
		for y: int in range(lo.y, hi.y + 1):
			for v: Venue in _squares.get(Vector2i(x, y), []):
				if v.at.distance_to(p) <= v.reach + radius and not out.has(v):
					out.append(v)
	return out


func venue(id: String) -> Venue:
	return _by_id.get(id)


## Rain or snow (0..1) of [param weather]: people stay inside in both.
static func wet(weather: Dictionary) -> float:
	return maxf(float(weather.get("regen", 0.0)), float(weather.get("schnee", 0.0)))


static func stands_of(model: String) -> Array:
	if not _stands.has(model):
		var list_of: Array = ClassDB.class_call_static(NATIVE, &"stands", model)
		# Behind them the beds of the flats upstairs, which the rules don't know.
		for s: Dictionary in HouseSeats.stands_of(model):
			if str(s["art"]) == BuildingPlaces.BED:
				list_of.append(s)
		_stands[model] = list_of
	return _stands[model]


## Name of clip number [param i] in the lists of [method Venue.guests].
static func clip_name(i: int) -> String:
	if _clips.is_empty():
		_clips = ClassDB.class_call_static(NATIVE, &"clips")
	return _clips[i] if i >= 0 and i < _clips.size() else ""
