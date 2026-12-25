class_name GuestPictures
extends RefCounted
## Pictures of single houses that are not in the furniture list of their GLB, from
## `resources/interiors/gemaelde.json`: {house: {"dazu": [[piece, motif, floor, x, y, z, degrees,
## size]], "tausch": [[floor, x, y, motif]]}}, in Blender metres as in [HouseList].
## "dazu" hangs a piece, "tausch" puts another motif into the frame that hangs there already.
## Thread-safe.

const FILE := "res://resources/interiors/gemaelde.json"
## How far a frame may have moved from the place in the file (m).
const REACH := 0.4

static var _houses: Dictionary = {}
static var _lock := Mutex.new()


## [param groups] ([method HouseList.read]) of the house [param key] with its pictures.
static func hung(key: String, groups: Array[Dictionary]) -> Array[Dictionary]:
	var own := houses().get(key, {}) as Dictionary
	for o: Array in own.get("tausch", []):
		swap(groups, int(o[0]), Vector2(o[1], -float(o[2])), str(o[3]))
	for o: Array in own.get("dazu", []):
		var turn := Basis(Vector3.UP, deg_to_rad(float(o[6]))).scaled(Vector3.ONE * float(o[7]))
		var at := Transform3D(turn, Vector3(o[3], o[5], -float(o[4])))
		groups.append(_group(str(o[0]), str(o[1]), int(o[2]), 0, at))
	return groups


## Shows [param motif] in the frame of [param floor_index] nearest to [param at] (xz); false when
## none hangs there.
static func swap(groups: Array[Dictionary], floor_index: int, at: Vector2, motif: String) -> bool:
	var best := REACH
	var from: Dictionary = {}
	var index := -1
	for g: Dictionary in groups:
		if int(g["e"]) != floor_index or not is_frame(str(g["teil"])):
			continue
		var xfs: Array[Transform3D] = g["xfs"]
		for i: int in xfs.size():
			var off := Vector2(xfs[i].origin.x, xfs[i].origin.z).distance_to(at)
			if off < best:
				best = off
				from = g
				index = i
	if index < 0:
		return false
	var places: Array[Transform3D] = from["xfs"]
	var place: Transform3D = places.pop_at(index)
	groups.append(_group(str(from["teil"]), motif, floor_index, int(from["saal"]), place))
	if places.is_empty():
		groups.erase(from)
	return true


## Whether [param piece] is a frame whose picture may change.
static func is_frame(piece: String) -> bool:
	return ["wandbild_", "gemaelde_", "bild_poster_"].any(piece.begins_with)


static func houses() -> Dictionary:
	_lock.lock()
	if _houses.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if raw is Dictionary:
			_houses = raw
	_lock.unlock()
	return _houses


static func _group(
	piece: String, motif: String, floor_index: int, hall: int, at: Transform3D
) -> Dictionary:
	var xfs: Array[Transform3D] = [at]
	return {
		"teil": piece, "motiv": motif, "e": floor_index, "saal": hall, "mid": at.origin, "xfs": xfs
	}
