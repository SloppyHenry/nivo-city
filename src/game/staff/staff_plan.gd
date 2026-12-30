class_name StaffPlan
extends RefCounted
## Who works where in a building and what they do right now. The rules and the lists are in Rust
## (`StaffNative`, `native/rust/src/staff/`): a function of the clock, the same for the server and
## all players. A building gets staff by an entry in `staff.json` there.

const NATIVE := &"StaffNative"
## Keys for talking to them: "dienst:<building>#<number>" ([ResidentMessage]).
const KEY := "dienst:"
const PER_PERSON := 7
## A seat this close (m) to one of the staff is theirs.
const SAME_SEAT := 0.35

static var _clips := PackedStringArray()
static var _people: Dictionary[String, Array] = {}


## What somebody does: feet (or cushion) in the model, turn, clip ("" on the way), pace.
class Pose:
	var at := Vector3.ZERO
	var turn := 0.0
	var clip := ""
	var since := 0.0
	var pace := 0.0

	## Where the feet of the figure are and how it stands; figures look towards +Z.
	func stand() -> Transform3D:
		var turned := Basis(Vector3.UP, turn)
		if clip.is_empty() or not StaffPlan.sits(clip):
			return Transform3D(turned, at)
		var hips := HouseSeats.HIPS - Vector3(0.0, SitFit.HIP_LIFT, 0.0)
		return Transform3D(turned, at - turned * hips)


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## [{job, dress}] of the model [param key], empty for most.
static func people(key: String) -> Array:
	if not _people.has(key):
		_people[key] = (
			Array(ClassDB.class_call_static(NATIVE, &"people", key)) if available() else []
		)
	return _people[key]


## Everybody in [param key] at [param seconds] of the server clock.
static func poses(key: String, seconds: float, mood: StaffMood) -> Array[Pose]:
	var out: Array[Pose] = []
	var raw: PackedFloat32Array = ClassDB.class_call_static(
		NATIVE, &"poses", key, seconds, mood.on, mood.off
	)
	if _clips.is_empty():
		_clips = ClassDB.class_call_static(NATIVE, &"clips")
	for i: int in range(0, raw.size(), PER_PERSON):
		var p := Pose.new()
		p.at = Vector3(raw[i], raw[i + 1], raw[i + 2])
		p.turn = raw[i + 3]
		p.clip = "" if raw[i + 4] < 0.0 else _clips[int(raw[i + 4])]
		p.since = raw[i + 5]
		p.pace = raw[i + 6]
		out.append(p)
	return out


static func sits(clip: String) -> bool:
	return bool(NightHands.entry(clip).get("sitzt", false))


## {name, title, text} of what person [param index] says; [param turn] counts the questions.
static func answer(
	site: String, key: String, index: int, state: String, turn: int, english: bool
) -> Dictionary:
	return ClassDB.class_call_static(NATIVE, &"answer", site, key, index, state, turn, english)


## The cushions the staff of [param key] sit on.
static func seats(key: String) -> PackedVector3Array:
	return ClassDB.class_call_static(NATIVE, &"seats", key) if available() else PackedVector3Array()


static func holds(kept: PackedVector3Array, seat: Vector3) -> bool:
	for p: Vector3 in kept:
		if p.distance_to(seat) < SAME_SEAT:
			return true
	return false


## The key for talking to person [param index] of the building [param site].
static func key_of(site: String, index: int) -> String:
	return "%s%s#%d" % [KEY, site, index]


## [building, number] of [param key]; ["", -1] if it is none.
static func parse(key: String) -> Array:
	var cut := key.rfind("#")
	if not key.begins_with(KEY) or cut < 0 or not key.substr(cut + 1).is_valid_int():
		return ["", -1]
	return [key.substr(KEY.length(), cut - KEY.length()), int(key.substr(cut + 1))]
