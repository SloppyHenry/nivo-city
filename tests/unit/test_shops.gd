extends "res://tests/test_case.gd"
## Shops: where they stand (deterministic, any order), the message, buying on the server and
## that clothes and haircuts of the catalog fit the avatar check.

const KINDS: Array[String] = [
	"ramen",
	"lebensmittel",
	"kleidung_guenstig",
	"schallplatten",
	"friseur",
	"tierbedarf",
	"tauchen",
	"automat"
]
const MODELS: Array[String] = [
	"laeden/friseur",
	"kulturmeile/plattenladen",
	"chinatown/dimsum",
	"laeden/kleidung_billig",
	"haeuser/stadthaus_laden",
	"aemter/rathaus",
	"haeuser/wohnhaus",
]


static func _city() -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for i: int in 42:
		var b := GlbPlacement.new()
		var key := MODELS[i] if i < MODELS.size() else MODELS[5 + i % 2]
		b.group = key.get_slice("/", 0)
		b.model = key.get_slice("/", 1)
		b.transform = Transform3D(Basis.IDENTITY, Vector3(float(i) * 40.0, 0.0, 0.0))
		var at := Vector2(float(i) * 40.0, 0.0)
		b.footprint = PackedVector2Array(
			[at + Vector2(-5, -5), at + Vector2(5, -5), at + Vector2(5, 5), at + Vector2(-5, 5)]
		)
		out.append(b)
	return out


static func _ids(map: ShopMap) -> Array[String]:
	var out: Array[String] = []
	for s: Dictionary in map.sites:
		out.append(str(s["id"]))
	out.sort()
	return out


func test_every_kind_stands_somewhere_and_the_order_does_not_matter() -> void:
	if not ShopRules.available():
		return
	var city := _city()
	var map := ShopMap.of(city)
	var kinds := {}
	for s: Dictionary in map.sites:
		kinds[str(s["art"])] = true
		assert_true(is_finite(float(s["x"])) and is_finite(float(s["z"])), "Ort")
	for k: String in KINDS:
		assert_true(kinds.has(k), "Ladenart %s fehlt" % k)
	var reversed := city.duplicate()
	reversed.reverse()
	assert_eq(_ids(ShopMap.of(reversed)), _ids(map), "Reihenfolge egal")
	assert_eq(_ids(ShopMap.of(city)), _ids(map), "gleiche Stadt, gleiche Läden")
	var hair := _site_of(map, "friseur")
	assert_eq(city[int(hair["gebaeude"])].model, "friseur", "Friseur im Friseur-Modell")
	assert_eq(map.site(str(hair["id"])), hair)
	assert_true(map.site("gibt_es_nicht").is_empty(), "unbekannte ID")


func test_the_message_is_checked() -> void:
	var msg := ShopMessage.buy(3, "anna", "ramen@1_2", "ramen", 2)
	assert_eq(GameMessage.problem(msg), "")
	msg.erase("ware")
	assert_false(GameMessage.problem(msg).is_empty(), "Ware fehlt")
	assert_true(ShopDesk.handles(ShopMessage.LADEN_KAUFEN), "Schalter")


func test_buying_on_the_server() -> void:
	if not ShopRules.available() or not LifeRules.available():
		return
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	var player := core.record("anna")
	ShopDesk.share(core, ShopMap.of(_city()))
	var ramen := _site_of(ShopDesk.shops_of(core), "ramen")
	core.clock.seconds = 0.0  # 21:00, the ramen bar is open
	var far := ShopDesk.answer(core, ShopMessage.buy(2, "anna", ramen["id"], "ramen", 1), player)
	assert_eq(str(far[-1]["typ"]), GameMessage.FEHLER, "nicht im Laden")
	_stand_at(player, ramen)
	var cash := player.wallet.cash
	var out := ShopDesk.answer(core, ShopMessage.buy(3, "anna", ramen["id"], "ramen", 2), player)
	assert_eq(str(out[-1]["typ"]), GameMessage.ZUSTAND, "Kauf angenommen")
	assert_eq(player.wallet.cash, cash - 18, "zwei Ramen")
	assert_eq(int((player.leben["inventar"] as Array)[0]["anzahl"]), 2)
	var poor := ShopDesk.answer(core, ShopMessage.buy(4, "anna", ramen["id"], "brot", 1), player)
	assert_eq(str(poor[-1]["text"]), "Das gibt es hier nicht")


func test_the_hairdresser_changes_the_profile() -> void:
	if not ShopRules.available() or not LifeRules.available():
		return
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return 1_800_000_000
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	var player := core.record("anna")
	ShopDesk.share(core, ShopMap.of(_city()))
	var hair := _site_of(ShopDesk.shops_of(core), "friseur")
	_stand_at(player, hair)
	var msg := ShopMessage.buy(5, "anna", hair["id"], "schnitt_irokese", 1)
	var out := ShopDesk.answer(core, msg, player)
	assert_eq(str(out[-1]["typ"]), GameMessage.ZUSTAND, "Schnitt angenommen")
	assert_eq(player.avatar["teile"]["frisur"], "irokese")
	assert_eq(AvatarCheck.problem(player.avatar), "")
	var again := ShopDesk.answer(core, msg, player)
	assert_eq(str(again[-1]["text"]), "Das trägst du schon")


func test_catalog_clothes_and_haircuts_fit_the_avatar_check() -> void:
	if not ShopRules.available():
		return
	var base := AvatarConfig.new().to_dict()
	var count := 0
	for kind: Variant in ShopRules.catalog():
		for w: Dictionary in (kind as Dictionary)["sortiment"]:
			if not str(w["art"]) in ["kleidung", "friseur"]:
				continue
			var look := base.duplicate(true)
			if w.get("teil") is Array:
				var id := str(w["teil"][1])
				match str(w["teil"][0]):
					"outfit":
						look["outfit"] = id
					"accessoire":
						look["accessoires"] = [id]
					var slot:
						look["teile"][slot] = id
			if w.get("farbe") is Array:
				look["farben"][str(w["farbe"][0])] = int(w["farbe"][1])
			for c: Array in w.get("farben", []):
				look["farben"][str(c[0])] = int(c[1])
			assert_eq(AvatarCheck.problem(look), "", str(w["id"]))
			count += 1
	assert_true(count >= 10, "Kleidung und Friseur im Katalog")


static func _site_of(map: ShopMap, kind: String) -> Dictionary:
	for s: Dictionary in map.sites:
		if str(s["art"]) == kind:
			return s
	return {}


static func _stand_at(player: PlayerRecord, site: Dictionary) -> void:
	player.move_to(Vector2(float(site["x"]), float(site["z"])), 0.0, player.mode, 0.0)


func test_a_shop_sign_reads_right_from_both_sides() -> void:
	var site := {"id": "a", "art": "discounter", "y": 0.0, "px": 3.0, "pz": 4.0}
	site.merge({"ox": 0.0, "oz": 1.0, "breite": 1.2})
	var sign := ShopWorld.shop_sign(site, "DISCOUNT")
	var words := sign.find_children("*", "Label3D", true, false)
	assert_eq(words.size(), 2, "zwei Seiten")
	var facing := Vector3.ZERO
	for w: Label3D in words:
		assert_true(not w.double_sided, "von hinten keine Spiegelschrift")
		assert_true(w.position.dot(w.basis.z) > ShopWorld.SIGN_DEPTH * 0.5, "vor dem Kasten")
		facing += w.basis.z
	assert_true(facing.is_zero_approx(), "Seiten zeigen voneinander weg")
	var panel := sign.get_node("Kasten") as MeshInstance3D
	var near := sign.position.z - (panel.mesh as BoxMesh).size.x * 0.5
	assert_true(near > 4.0, "der Kasten steckt nicht in der Wand")
	sign.free()
