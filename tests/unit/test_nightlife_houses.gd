extends "res://tests/test_case.gd"
## Pubs, bars and clubs ([NightlifeModels]): doors, stages, snow, signs, collision, rooms,
## and the clips of the figures inside.

const NO_DOOR := "nachtleben/strandbar"
const OUTFIT := "koerper/koerper_casual_m.glb"


func _scene(key: String) -> Node3D:
	return (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D


func test_every_house_has_all_stages_snow_and_signs() -> void:
	for key: String in NightlifeModels.all():
		assert_true(BuildingAssets.near_mesh(key).get_surface_count() > 0, key + " near")
		assert_true(BuildingAssets.mid_mesh(key) != null, key + " mid")
		var near := BuildingAssets.aabb(key)
		var far := BuildingAssets.far_mesh(key).get_aabb()
		assert_true(absf(far.size.y - near.size.y) < 2.5, key + " far stage as high as near")
		assert_true(BuildingAssets.mitte_ab(key) < BuildingAssets.fern_ab(key), key)
		var root := _scene(key)
		assert_true(GlbMeta.find_part(root, "_schnee") != null, key + " snow")
		var signs := root.find_children("*_schrift*", "MeshInstance3D", true, false)
		assert_true(not signs.is_empty(), key + " sign")
		root.free()


func test_doors_slide_open_with_their_handles() -> void:
	for key: String in NightlifeModels.all():
		var doors := BuildingAssets.entrances(key)
		if key == NO_DOOR:
			assert_eq(doors.size(), 0, key)
			continue
		assert_eq(doors.size(), 1, key)
		var parts := EntranceDoors.parts(key)
		var leaves := (doors[0]["doors"] as PackedStringArray).size()
		assert_eq(parts.size(), leaves * 2, key + ": leaves and handles")
		for part: Dictionary in parts:
			assert_true((part["slide"] as Vector3).length() > 0.6, key + " " + part["name"])


func test_every_house_can_be_entered() -> void:
	var catalog := InteriorCatalog.load_file()
	for key: String in NightlifeModels.all():
		if key == NO_DOOR:
			continue
		assert_true(catalog.has(key), key)
		var entry := catalog.entry(key)
		var at: Vector3 = (entry["tueren"] as Array)[0]["pos"]
		var door: Vector3 = BuildingAssets.entrances(key)[0]["pos"]
		assert_true(Vector2(at.x - door.x, at.z - door.z).length() < 0.05, key + " door")
		var model := InteriorModel.from_scene(key, load(BuildingAssets.path(key)), entry)
		assert_true(model.floors >= 1 and model.inside.has_volume(), key)


func test_terrace_belongs_to_the_lot_but_not_to_the_house() -> void:
	for key: String in NightlifeModels.all():
		var lot := NightlifeModels.lot(key)
		var root := _scene(key)
		var deep := float(GlbMeta.extras(root).get("terrasse_tiefe_m", 0.0))
		root.free()
		assert_almost_eq(float(NightlifeModels.TERRACE_M[key]), deep, 0.001, key)
		if key != NO_DOOR:
			assert_true(lot.size.y > BuildingAssets.rect(key).size.y + 1.9, key)


func test_editor_lists_the_houses() -> void:
	var tabs := BuildingCatalog.tabs()
	for area: String in NightlifeModels.AREAS:
		for key: String in NightlifeModels.AREAS[area]:
			assert_true((tabs[area] as Array).has(key), area + " " + key)
	for area: String in tabs:
		for key: String in tabs[area]:
			assert_true(not key.begins_with("partyschiff/"), key)


func test_night_clips_fit_every_body() -> void:
	var body := (load(V2Mapping.resolve(OUTFIT)) as PackedScene).instantiate() as Node3D
	var ap := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var mounts: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://assets/models/innen/nachtleben/befestigung.json")
	)
	for clip: String in mounts["clips"]:
		var n := NightClips.ensure(ap, clip)
		assert_true(n != &"" and ap.has_animation(n), clip)
		var anim := ap.get_animation(n)
		assert_eq(anim.loop_mode == Animation.LOOP_LINEAR, clip.ends_with("-loop"), clip)
		assert_almost_eq(anim.length, float(mounts["clips"][clip]["dauer_s"]), 0.05, clip)
		var bone := anim.track_get_path(0)
		assert_true(ap.get_node(ap.root_node).has_node(NodePath(bone.get_concatenated_names())))
	body.free()


## Clubs get neon at walls, counter, stage and dance floor, large pubs more lamps, all from the
## data in the model; small pubs keep their own light.
func test_clubs_and_large_pubs_get_more_light() -> void:
	for name: String in ["grossraumdisco", "techno_club", "livemusik"]:
		var data := _floor(name)
		assert_true((data["neon"] as Array).size() >= 4, name + ": neon on every wall")
		var colors := {}
		for l: Dictionary in data["lichter"]:
			colors[l["farbe"]] = true
		for c: Color in [NeonPalette.NEON_CYAN, NeonPalette.NEON_PINK, NeonPalette.NEON_VIOLET]:
			assert_true(colors.has(c), "%s: light in %s" % [name, c.to_html(false)])
		assert_true((data["lichter"] as Array).size() <= 32, name + ": not too many lights")
	for name: String in ["brauhaus", "billardkneipe"]:
		assert_eq((_floor(name)["neon"] as Array).size(), 0, name + ": no neon")
		assert_true(_lamps(name) >= 4, name + ": more lamps")
	assert_eq(_lamps("irish_pub"), 0, "a small pub keeps its light")


func _floor(name: String) -> Dictionary:
	return _model(name).floor_data(0, false)


func _lamps(name: String) -> int:
	return _model(name)._venue.size()


func _model(name: String) -> InteriorModel:
	var key := "nachtleben/" + name
	var entry := InteriorCatalog.load_file().entry(key)
	return InteriorModel.from_scene(key, load(BuildingAssets.path(key)), entry)


## The guest room of the rooftop bar is open to all; the rooms of its flats are not there for
## somebody who is in a flat of their own.
func test_places_of_flats_are_gone_while_the_player_is_in_a_flat() -> void:
	var venues := NightVenues.new()
	venues.add("nachtleben/rooftop_bar", Transform3D.IDENTITY)
	var house := venues.list[0]
	var use := NightUse.new()
	var seen := {true: 0, false: 0}
	for i: int in house.stands.size():
		if not bool(house.stands[i]["frei"]):
			continue
		var here: Vector3 = house.stands[i]["pos"]
		use.elsewhere = func() -> bool: return false
		assert_true(use._in_reach(house, here).has(i), "stand %d" % i)
		use.elsewhere = func() -> bool: return true
		assert_eq(use._in_reach(house, here).has(i), not house.in_flat(i), "stand %d" % i)
		seen[house.in_flat(i)] += 1
	assert_true(seen[true] > 5 and seen[false] > 5, str(seen))
	use.prompt.free()
	use.free()


## The rooms above the rooftop bar are nobody's flat to buy: their doors open by themselves, so
## the beds in the model can be reached.
func test_doors_above_the_rooftop_bar_are_not_locked() -> void:
	var holder := Node3D.new()
	var model := _model("rooftop_bar")
	assert_eq(model.floors, 1, "a whole house, entered without choosing a flat")
	InteriorLeaves.hang(model, 0, holder)
	var leaves := holder.get_node(InteriorLeaves.NODE_NAME).get_children()
	assert_eq(leaves.size(), 17)
	for leaf: InteriorLeaf in leaves:
		assert_eq(leaf._shape, null, leaf.name + " is shut")
	holder.free()
