extends "res://tests/test_case.gd"
## The ruin of the power station: every house can be entered, every lever moves a part the model
## has or says why it does not, and the scaffolds of the shelter carry whoever climbs them.

const G := "ruine/ruine_"
const HOUSES: Array[String] = [
	"einlauf",
	"halle",
	"kontrolle",
	"kuehlturm_1",
	"kuehlturm_2",
	"reaktor",
	"wachturm",
	"werkstor",
]
const OUTSIDE: Array[String] = [
	"mauer_ecke", "mauer_gerade", "schutzbau", "zaun_ecke", "zaun_gerade"
]


func after_each() -> void:
	WalkDecks.clear()


func test_all_buildings_can_be_entered() -> void:
	var catalog := InteriorCatalog.load_file()
	for n: String in HOUSES:
		assert_true(catalog.has(G + n), n)
		var entry := catalog.entry(G + n)
		assert_true(bool(entry.get("ganz", false)), n + " ganz")
		assert_false((entry.get("tueren", []) as Array).is_empty(), n + " Tür")
		assert_true(InteriorSites.BY_MAP.has(G + n), n)


func test_every_piece_has_its_far_stage_and_is_solid() -> void:
	for n: String in HOUSES + OUTSIDE:
		assert_true(ResourceLoader.exists(BuildingAssets.path(G + n)), n)
		assert_true(ResourceLoader.exists(FarMatch.generated(G + n)), n + " fern")


func test_every_lever_moves_something_or_says_why_not() -> void:
	for n: String in HOUSES:
		var root := (load(BuildingAssets.path(G + n)) as PackedScene).instantiate()
		for plan: Dictionary in WorksState.plans(G + n):
			var label := "%s %s" % [n, plan["name"]]
			var stills: Array = plan["stellungen"]
			assert_eq((plan["texte"] as Array).size(), stills.size(), label)
			for part: String in plan.get("teile", {}):
				var hit := root.find_children("*" + part + "*", "", true, false)
				assert_false(hit.is_empty(), label + ": " + part)
			var moves := stills.any(func(s: Array) -> bool: return s != stills[0])
			var says := str((plan.get("meldung", ["", ""]) as Array)[1]) != ""
			assert_true(moves or says or bool(plan.get("schranken", false)), label)
		root.free()


func test_the_scaffolds_of_the_shelter_carry() -> void:
	var p := GlbPlacement.new()
	p.group = "ruine"
	p.model = "ruine_schutzbau"
	p.transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(100.0, 3.0, 50.0))
	WorksStairs.raise([p] as Array[GlbPlacement])
	var all: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://tools/dev/kraftwerk/ruine_wege.json")
	)
	for way: Array in all["ruine_schutzbau"]:
		var y := p.transform.origin.y
		var last := WorksState.vec(way[0])
		for raw: Array in way:
			var goal := WorksState.vec(raw)
			for k: int in 101:
				var at := p.transform * last.lerp(goal, k / 100.0)
				var next := WalkDecks.height_at(at.x, at.z, y)
				if is_nan(next) and y > p.transform.origin.y:
					assert_true(false, "trägt bei %s" % last.lerp(goal, k / 100.0))
					return
				y = p.transform.origin.y if is_nan(next) else next
			last = goal
		assert_almost_eq(y, 15.0, 0.05)


func test_nothing_glows_without_power() -> void:
	for n: String in ["kontrolle", "halle", "reaktor"]:
		var root := (load(BuildingAssets.path(G + n)) as PackedScene).instantiate()
		var extras := GlbMeta.extras(root)
		root.free()
		assert_true(bool(extras.get(HouseList.DEAD, false)), n)
		for g: Dictionary in HouseList.read(extras):
			assert_true(g[HouseList.DEAD], "%s %s" % [n, g["teil"]])
	assert_eq(InteriorPiece.dead_material().get_shader_parameter(&"dead"), true)
	assert_false(InteriorPiece.material().get_shader_parameter(&"dead") == true)


func test_screens_are_dark_without_power() -> void:
	var desk := load(InteriorPiece.path("kw_leitpult")) as InteriorPiece
	var lit := 0
	for i: int in desk.extras.size():
		var std := desk.extra_material(i, "") as StandardMaterial3D
		if std == null or not std.emission_enabled:
			continue
		lit += 1
		var dark := InteriorPiece.without_power(std) as StandardMaterial3D
		assert_false(dark.emission_enabled)
		assert_true(std.emission_enabled, "das heile Pult leuchtet weiter")
	assert_true(lit > 0, "das Pult hat leuchtende Anzeigen")


## The walk around the basin counts as inside all the way round, else the figure is put in front
## of the tower.
func test_the_ring_of_the_towers_is_indoors() -> void:
	for key: String in ["kraftwerk/kw_kuehlturm", G + "kuehlturm_1", G + "kuehlturm_2"]:
		var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate()
		var rooms: Array = JSON.parse_string(str(GlbMeta.extras(root)["raeume"]))
		root.free()
		for i: int in 72:
			var at := Vector2.from_angle(TAU * i / 72.0) * 33.7
			var p := Vector3(at.x, 0.3, at.y)
			assert_false(InteriorRooms.outdoors(rooms, p), "%s bei %s" % [key, p])


## The control room has the same wall and desks as the one that works, but torn out, without
## people, and rubble and plants stop nobody.
func test_the_control_room_is_devastated() -> void:
	var root := (load(BuildingAssets.path(G + "kontrolle")) as PackedScene).instantiate()
	var walls := 0
	var desks := 0
	for g: Dictionary in HouseList.read(GlbMeta.extras(root)):
		var part := str(g["teil"])
		assert_false(part.begins_with("kw_leitpult") or part.begins_with("kw_warte_"), part)
		if not part.begins_with("ruine_"):
			continue
		assert_true(InteriorPiece.exists(part), part)
		var count := (g["xfs"] as Array).size()
		walls += count if part.begins_with("ruine_warte_wand_") else 0
		desks += count if part.begins_with("ruine_warte_pult_") else 0
		if part.begins_with("ruine_lose_"):
			var free := HouseFurniture.PASSABLE.any(
				func(n: String) -> bool: return part.begins_with(n)
			)
			assert_true(free, part)
	root.free()
	assert_eq(walls, 8)
	assert_eq(desks, 7)
	assert_true(StaffPlan.people(G + "kontrolle").is_empty(), "niemand arbeitet hier")
