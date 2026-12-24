extends "res://tests/test_case.gd"
## Chairs, benches and beds of ordinary houses (`plaetze_json`): read from the model's extras,
## given out by the server to one person each, taken by day by citizens in public houses, and
## the figure's hips end up on the cushion ([HouseSeats]).

const HOUSE := "tools/dev/innenraum/testhaus.gd"

var _house: GDScript = load("res://" + HOUSE)


func before_each() -> void:
	_house.call(&"put")


func after_each() -> void:
	BuildingPlaces.clear()
	HouseSeats.clear()


static func _key() -> String:
	return "oeffentlich/testhaus"


static func _map() -> ShopMap:
	var map := ShopMap.new()
	map.venues = NightVenues.new()
	map.venues.add(_key(), Transform3D(Basis(Vector3.UP, 0.7), Vector3(40.0, 1.0, 60.0)))
	return map


static func _core() -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	for i: int in 2:
		core.handle(GameMessage.hello(1 + i, ["anna", "ben"][i], ["Anna", "Ben"][i]))
	ShopDesk.share(core, _map())
	return core


static func _first(v: NightVenues.Venue, art: String) -> int:
	for i: int in v.stands.size():
		if str(v.stands[i]["art"]) == art:
			return i
	return -1


func test_extras_in_blender_metres_become_places_in_the_model() -> void:
	var seat := '[{"art":"sitz","teil":"stuhl","e":1,"x":2,"y":3,"z":3.7,"grad":90}]'
	BuildingPlaces.use("a/b", seat, "")
	var s: Dictionary = BuildingPlaces.seats("a/b")[0]
	assert_eq(s["pos"], Vector3(2.0, 3.7, -3.0))
	assert_eq(s["etage"], 1)
	assert_eq(s["art"], "sitz")
	# Blender: 0 looks to +y, 90 (anticlockwise from above) to -x.
	var looks := Basis(Vector3.UP, deg_to_rad(s["rot"])) * Vector3.FORWARD
	assert_true(looks.distance_to(Vector3.LEFT) < 0.001, str(looks))
	assert_true(BuildingPlaces.seats("a/unbekannt").is_empty())
	assert_true(BuildingPlaces.encode({"plaetze_json": "kaputt"}).is_empty(), "broken text")


func test_the_server_gives_a_place_to_one_person() -> void:
	var core := _core()
	var v := ShopDesk.shops_of(core).venues.list[0]
	core.clock.seconds = 0.0
	var bed := _first(v, "liege")
	assert_true(bed >= 0 and v.stands.size() >= 6, "places: %d" % v.stands.size())
	var use := func(who: String, i: int) -> Array:
		return core.handle(NightMessage.use(9, who, v.id, i))
	assert_eq(str(use.call("anna", bed)[0]["typ"]), GameMessage.FEHLER, "too far away")
	for who: String in ["anna", "ben"]:
		var p := v.spot(bed)
		core.record(who).position = Vector2(p.x + 0.4, p.z)
		core.record(who).has_position = true
	var out: Array = use.call("anna", bed)
	assert_eq(out.size(), 2, "both players are told")
	assert_eq(out[1]["belegt"], {v.id: {str(bed): "anna"}})
	assert_eq(str(use.call("ben", bed)[0]["typ"]), GameMessage.FEHLER, "taken")
	HomeUseDesk.stand_up(core, "anna")
	assert_eq(str(use.call("ben", bed)[0]["typ"]), NightMessage.NACHT_STAND, "free again")


func test_citizens_sit_in_public_houses_by_day_never_on_beds() -> void:
	var v := _map().venues.list[0]
	var seen := {}
	for t: int in range(0, 6000, 200):
		var there := v.guests(t, 11.0, 0.0, PackedInt32Array())
		for k: int in range(0, there.size(), 4):
			seen[int(there[k])] = true
			assert_eq(NightVenues.clip_name(int(there[k + 2])), "sitzen-loop")
		assert_true(v.guests(t, 3.0, 0.0, PackedInt32Array()).is_empty(), "closed at night")
	assert_true(seen.size() >= 4, "seats used in the course of a day: %d" % seen.size())
	for i: int in seen:
		assert_eq(str(v.stands[i]["art"]), "sitz")
	var home := NightVenues.new()
	var text := '[{"art":"sitz","x":0,"y":0,"z":0.7,"grad":0}]'
	BuildingPlaces.use("villen/testvilla", text, "")
	home.add("villen/testvilla", Transform3D.IDENTITY)
	for t: int in range(0, 6000, 200):
		assert_true(home.list[0].guests(t, 11.0, 0.0, PackedInt32Array()).is_empty(), "a home")


func test_near_finds_every_house_with_a_stand_in_reach() -> void:
	var venues := NightVenues.new()
	for i: int in 30:
		venues.add(_key(), Transform3D(Basis(), Vector3(i * 23.0 - 300.0, 0.0, i * 11.0)))
	for x: float in [-300.0, -111.0, 3.0, 250.0]:
		var at := Vector2(x, 77.0)
		var want := 0
		for v: NightVenues.Venue in venues.list:
			want += int(v.at.distance_to(at) <= v.reach + 42.0)
		assert_eq(venues.near(at, 42.0).size(), want, str(at))


func test_the_players_hips_are_on_the_cushion_and_the_body_on_the_mattress() -> void:
	var v := _map().venues.list[0]
	var figure := Avatar.new()
	figure.apply(AvatarProfile.config(AvatarProfile.fallback("anna")))
	var chair := _first(v, "sitz")
	figure.motion.set_sitting(true)
	figure.player.seek(figure.player.current_animation_length, true)
	figure.skeleton.force_update_all_bone_transforms()
	var at := v.place(chair, figure)
	var cushion := v.xf * (v.stands[chair]["polster"] as Vector3)
	var hips := at * figure.bone_position("Hips")
	assert_true(hips.distance_to(cushion) < 0.12, "hips %s, cushion %s" % [hips, cushion])
	var knee := at * figure.bone_position("LowerLeg.L") - hips
	assert_true(knee.dot(_front(v, chair)) > 0.2, "knees point to the front: %s" % knee)
	figure.free()
	figure = Avatar.new()
	figure.apply(AvatarProfile.config(AvatarProfile.fallback("anna")))
	var bed := _first(v, "liege")
	figure.motion.rest()
	figure.player.seek(0.0, true)
	figure.skeleton.force_update_all_bone_transforms()
	at = v.place(bed, figure)
	var mattress := v.xf * (v.stands[bed]["polster"] as Vector3)
	hips = at * figure.bone_position("Hips")
	var head := at * figure.bone_position("Head")
	for p: Vector3 in [hips, head]:
		assert_true(p.y > mattress.y and p.y < mattress.y + 0.4, "%s over %s" % [p, mattress])
	assert_true((hips - head).dot(_front(v, bed)) > 0.3, "the head lies at the head end")
	figure.free()


## Where one looks to from stand [param i].
static func _front(v: NightVenues.Venue, i: int) -> Vector3:
	return v.xf.basis * (Basis(Vector3.UP, deg_to_rad(v.stands[i]["rot"])) * Vector3.FORWARD)


func test_the_citizens_clip_fits_the_seat() -> void:
	var figure := NightFigure.new()
	figure.setup(7)
	figure.play("sitzen-loop", 0.0)
	figure._player.seek(0.0, true)
	var bones := figure._skeleton
	bones.force_update_all_bone_transforms()
	var frame := SeatPoint._frame(bones, figure)
	var hips := frame * bones.get_bone_global_pose(bones.find_bone("Hips")).origin
	var knee := frame * bones.get_bone_global_pose(bones.find_bone("LowerLeg.L")).origin
	var off := hips.distance_to(HouseSeats.HIPS)
	assert_true(off < 0.05, "hips %s, knee %s, HIPS %s" % [hips, knee, HouseSeats.HIPS])
	figure.free()
