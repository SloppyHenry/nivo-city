class_name HomeLights
extends RefCounted
## Light switches at home. One hangs beside the entrance of every home, more can be put up in the
## furnishing editor. A switch works for its room: every lamp in it and the room's own light
## (`dunkel` of the home state, `einrichtung_teile.rs`).

## Uid of the switch beside the entrance (`einrichtung_teile::EINGANG`).
const DOOR := "eingang"
const MODEL := "lichtschalter"
const WORN := "lichtschalter_schrott"
const WORN_WALL := "wand_spilunke"
## Lower edge above the floor (m).
const HEIGHT := 1.05
## Half the width of the door with its frame (`wohnungstuer_innen`): nearer, the frame hides the switch.
const FRAME_HALF := 0.82
## Possible distances from the middle of the door (m). Positive is the side of the pet notice,
## which hangs from 0.85 to 1.55 m, but higher than the switch; the car picture ([WorkshopSpot])
## hangs on either side.
const BESIDE: Array[float] = [-0.95, 0.95, -1.2, 1.7, -1.5, 2.7]
## Least distance (m) along the wall from the middle of the switch to that of the car picture.
const PICTURE_GAP := WorkshopSpot.SIZE.x * 0.5 + 0.12
## Half the depth of the switch plus the gap to the wall (m).
const OFF_WALL := 0.02
## Pieces higher than this (m) in front of the switch would hide it.
const LOW := 0.95
## What is left of the room's own light in a dark room.
const DARK := 0.06
const FADE_S := 0.25
const FULL := &"volle_kraft"
## Small orientation light of a switch, on while the room is dark.
const PILOT := "glimm"


## Hangs the switch beside the door of [param room] into [param holder] (room space).
static func hang_switch(room: InteriorRoom, state: Dictionary, holder: Node3D) -> Node3D:
	if room.model == null or (room.model.entry.get("tueren", []) as Array).is_empty():
		return null
	var teil := WORN if str(state.get("wand", "")) == WORN_WALL else MODEL
	var node := HomeFurnishing.instantiate_piece(teil)
	if node == null:
		return null
	var out := room.door_outward()
	var turn := PetHome.notice_side(room)
	var side := Vector3(-out.z, 0.0, out.x) * turn
	var picture := WorkshopSpot.side_in(room) * turn
	var door := on_wall(room, out)
	var spot := Vector3.INF
	for way: float in BESIDE:
		var at := door + side * way
		if absf(way - picture) < PICTURE_GAP:
			continue
		if spot == Vector3.INF and _fits(room, state, at, out):
			spot = at
	if spot == Vector3.INF:
		spot = door + side * BESIDE[1]
	node.name = "LichtschalterEingang"
	node.position = Vector3(spot.x, HomeEditorSnap.FLOOR_Y + HEIGHT, spot.z)
	node.rotation.y = atan2(out.x, out.z)
	node.set_meta("piece", {"uid": DOOR, "teil": teil, "wand": _wall(out)})
	holder.add_child(node)
	return node


## Middle of the door on the inner face of its wall. The door point itself is in the middle of
## the wall or outside; the inner faces are where the furnishing editor hangs things, too.
static func on_wall(room: InteriorRoom, out: Vector3) -> Vector3:
	var at := room.door_point()
	var wide := float(room.model.room_meta.get("breite_m", 0.0))
	var deep := float(room.model.room_meta.get("tiefe_m", 0.0))
	if absf(out.x) > absf(out.z) and wide > 0.4:
		at.x = signf(out.x) * snappedf(wide - 0.2, 0.5) * 0.5
	elif absf(out.z) >= absf(out.x) and deep > 0.4:
		at.z = signf(out.z) * snappedf(deep - 0.2, 0.5) * 0.5
	return at - out * OFF_WALL


static func _wall(out: Vector3) -> String:
	if absf(out.x) > absf(out.z):
		return "+x" if out.x > 0.0 else "-x"
	return "+z" if out.z > 0.0 else "-z"


## Is the wall free at [param at]: still wall there, nothing hanging or standing in front?
static func _fits(room: InteriorRoom, state: Dictionary, at: Vector3, out: Vector3) -> bool:
	if not room.contains(room.to_global(at - out * 0.5)):
		return false
	for d: Dictionary in state.get("moebel", []):
		var size := HomeUseAim.footprint(str(d["teil"]))
		if int(d.get("rot", 0)) % 2 != 0:
			size = Vector2(size.y, size.x)
		var gap := Vector2(absf(at.x - float(d["x"])), absf(at.z - float(d["z"]))) - size * 0.5
		var hangs := not str(d.get("wand", "")).is_empty()
		if maxf(gap.x, gap.y) < 0.12 and (hangs or HomeUseAim.height(str(d["teil"])) > LOW):
			return false
	return true


## Is the light on in the room around [param at] (room space)?
static func lit(state: Dictionary, areas: Array, at: Vector3) -> bool:
	var dark: Array = state.get("dunkel", [])
	return (
		dark.is_empty() or not _number(areas, at) in dark.map(func(n: float) -> int: return int(n))
	)


## Rooms of the home [param state]: `[{nr, rects}]`.
static func areas(state: Dictionary) -> Array:
	if (state.get("dunkel", []) as Array).is_empty():
		return []
	return HomeRules.surface_areas(state).get("raeume", [])


static func _number(rooms: Array, at: Vector3) -> int:
	var best := 0
	var best_d := INF
	for r: Dictionary in rooms:
		for q: Array in r["rects"]:
			var dx := maxf(maxf(float(q[0]) - at.x, at.x - float(q[2])), 0.0)
			var dz := maxf(maxf(float(q[1]) - at.z, at.z - float(q[3])), 0.0)
			if dx * dx + dz * dz < best_d:
				best_d = dx * dx + dz * dz
				best = int(r["nr"])
	return best


## Shows the own light of the rooms: [param room]'s lights fade in dark ones.
static func show_rooms(room: InteriorRoom, state: Dictionary, rooms: Array) -> void:
	if room == null or room.floor_node() == null:
		return
	for n: Node in room.floor_node().get_children():
		var l := n as OmniLight3D
		if l == null:
			continue
		if not l.has_meta(FULL):
			l.set_meta(FULL, l.light_energy)
		var share := 1.0 if lit(state, rooms, l.position) else DARK
		var goal := float(l.get_meta(FULL)) * share
		if l.is_inside_tree() and not is_equal_approx(l.light_energy, goal):
			l.create_tween().tween_property(l, "light_energy", goal, FADE_S)


## The small light of switch [param node], to find it in the dark.
static func show_pilot(node: Node3D, teil: String, on: bool) -> void:
	var pilot := HomeParts.part_of(node, teil, PILOT)
	if pilot != null:
		pilot.visible = not on
