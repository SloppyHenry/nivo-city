extends "res://tools/dev/npc/nacht_haeuser_lauf.gd"
## Sits down in the stands of the arena and gets up again, for [code]arena_probe_lauf.gd[/code]:
## on a free seat and on one where somebody of the audience sits, who has to make room.

const OUT := "res://.tmp/shots/arena/"
## Around here (in the hall) the seats are looked for.
const STAND := Vector3(-24.0, 4.0, -4.0)
## Somebody sits on a cushion if they are this close to it (m, flat) and not a row above.
const ON_SEAT := 0.25
const SAME_ROW := 1.0
## Stairs the figure itself walks up and down: foot and head on the floor beside them.
const STAIRS := {
	"foyer": [Vector3(17.2, 0.0, -61.0), Vector3(17.2, 6.2, -50.4)],
	"umgang": [Vector3(42.1, 0.0, 22.3), Vector3(42.1, 3.1, 28.2)],
	"rang": [Vector3(0.0, 1.5, -18.6), Vector3(0.0, 10.7, -34.5)],
}
## So long it is pressed against the railing at an angle (pictures at 60 per second).
const PRESSED := 240

## Started like the main menu: with the terrain of the map.
var menu := false
var _hall: ArenaHall


## Up and down some stairs with the figure of the player, then up again at an angle into the
## railing; it must neither hang nor fall.
func _climb() -> void:
	_modes.avatar.camera.make_current()
	for label: String in STAIRS:
		var foot: Vector3 = STAIRS[label][0]
		var head: Vector3 = STAIRS[label][1]
		_put_down(foot)
		await _wait(1.0)
		for goal: Vector3 in [head, foot]:
			await _walk_to(_hall.to_global(goal))
			var at := _hall.to_local(_modes.avatar.global_position)
			var where := "oben" if goal == head else "unten"
			_check(at.distance_to(goal) < 0.5, "Treppe %s: %s, bei %s" % [label, where, at])
			await _save("treppe_%s_%s" % [label, where])
		if label != "rang":  # open to the rows of seats
			await _press(label, foot, head)


func _press(label: String, foot: Vector3, head: Vector3) -> void:
	var av := _modes.avatar
	var ahead := (_hall.basis * (head - foot) * Vector3(1, 0, 1)).normalized()
	for angle: float in [45.0, -45.0]:
		_put_down(foot)
		await _wait(0.5)
		var way := ahead.rotated(Vector3.UP, deg_to_rad(angle))
		av.set_physics_process(false)
		for k: int in PRESSED:
			av.step(1.0 / 60.0, Vector2(way.x, way.z), false)
			if k % 3 == 0:
				await get_tree().process_frame
		av.set_physics_process(true)
		var at := _hall.to_local(av.global_position)
		_check(at.y > 1.0, "Treppe %s: %d° ins Geländer, bei %s" % [label, angle, at])


func _sit() -> void:
	_modes.avatar.camera.make_current()
	_put_down(STAND)
	await _wait(1.0)
	var house := _use.venues.venue(InteriorGame.site_id(Arena.MODEL, _hall.transform))
	_check(house != null, "Plätze der Halle bekannt")
	if house != null:
		await _sit_on(house, false, "frei")
		await _sit_on(house, true, "besetzt")


## [param held]: somebody of the audience sits there.
func _sit_on(house: NightVenues.Venue, held: bool, label: String) -> void:
	var i := _seat(house, held)
	_check(i >= 0, "Platz gefunden (%s)" % label)
	if i < 0:
		return
	var seat: Vector3 = house.stands[i]["pos"]
	_put_down(seat)
	await _wait(1.0)
	_key()
	await _wait(2.0)
	var mine := _use.life.taken_in(house)
	_check(_use.is_seated(), "%s: sitzt" % label)
	_check(mine == PackedInt32Array([i]), "%s: auf Platz %d, belegt %s" % [label, i, mine])
	_check(not _is_held(house, i, _people()), "%s: niemand sonst auf dem Platz" % label)
	await _save("sitzt_%s_spieler" % label)
	var ahead := Basis(Vector3.UP, deg_to_rad(house.stands[i]["rot"])) * Vector3.FORWARD
	_look(
		_hall.to_global(seat + ahead * 2.6 + Vector3.UP * 1.9), _hall.to_global(seat + Vector3.UP)
	)
	await _wait(1.0)
	await _save("sitzt_%s_vorn" % label)
	_modes.avatar.camera.make_current()
	_check(_use.escape_close(), "%s: Esc steht auf" % label)
	await _wait(1.5)
	var at := _hall.to_local(_modes.avatar.global_position)
	_check(not _use.is_seated() and at.distance_to(seat) < 2.0, "%s: steht, bei %s" % [label, at])
	_check(_is_held(house, i, _people()) == held, "%s: Platz danach wie vorher" % label)


## The seat nearest to [constant STAND] that is [param held] by the audience or not; -1 if none.
func _seat(house: NightVenues.Venue, held: bool) -> int:
	var people := _people()
	var order := range(house.stands.size())
	var gap := func(i: int) -> float: return (house.stands[i]["pos"] as Vector3).distance_to(STAND)
	order.sort_custom(func(a: int, b: int) -> bool: return gap.call(a) < gap.call(b))
	for i: int in order.slice(0, 400):
		if _is_held(house, i, people) == held:
			return i
	return -1


static func _is_held(house: NightVenues.Venue, i: int, people: PackedVector3Array) -> bool:
	var seat: Vector3 = house.stands[i]["polster"]
	for p: Vector3 in people:
		var flat := Vector2(p.x - seat.x, p.z - seat.z).length()
		if flat < ON_SEAT and absf(p.y - seat.y) < SAME_ROW:
			return true
	return false


## Where everybody of the audience is, in the hall.
func _people() -> PackedVector3Array:
	var rules := (_hall.get_node("Programm") as ArenaShow).audience.rules
	var out := PackedVector3Array()
	var far: PackedFloat32Array = rules.call(&"far")
	for k: int in range(
		0, far.size(), ClassDB.class_get_integer_constant(ArenaShow.NATIVE, &"PER_FAR")
	):
		out.append(Vector3(far[k + 3], far[k + 7], far[k + 11]))
	for f: Dictionary in rules.call(&"figures"):
		out.append(f["pos"])
	return out


func _put_down(at: Vector3) -> void:
	var p := _hall.to_global(at)
	_use.client.jump_next = true
	_modes.avatar.position.y = p.y
	_modes.avatar.place(Vector2(p.x, p.z), _hall.rotation.y)
	_modes.avatar.position.y = p.y


func _save(label: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(
		OUT + ("menue_" if menu else "") + label + ".png"
	)
