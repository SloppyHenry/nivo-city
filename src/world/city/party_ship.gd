class_name PartyShip
extends RefCounted
## The party ship moored at its pier: a map prop ([constant PROP]) marks the edge of the bank,
## the pier runs out along -z from there. Gives the pubs' rules the ship's place, the figure
## its decks ([WalkDecks]) and solid parts, and builds the picture ([PartyShipView]).

const MODEL := "partyschiff/partyschiff"
const PIER := "partyschiff/anleger"
const GANGWAY := "partyschiff/anleger_gangway"
const PROP := "partyschiff"
## Solid parts of the models (`tools/dev/haus/deck_solids.py`).
const SOLIDS := "res://resources/world/deck_solids.json"
## Water level where the lookup does not know the water.
const LEVEL := -0.2
## The ship in the pier's space (`liegeplatz_json` of the model): its origin 1 m below water,
## the right gate at the platform.
const BERTH := Vector3(1.75, -1.0, -17.95)
const BERTH_TURN := -PI * 0.5
## Floor of the pier above the water, length of the gangway to the bank.
const PIER_Y := 0.75
const GANGWAY_M := 4.0
const JETTY := Rect2(-1.25, -10.1, 2.5, 10.1)
const PLATFORM := Rect2(-9.0, -14.3, 18.0, 4.3)
const RAMP := Rect2(-0.9, 0.0, 1.8, GANGWAY_M + 0.3)
## Decks of the ship (`begehbar_json`): the upper one leaves out the stairwell.
const MAIN_Y := 1.75
const UPPER_Y := 5.0
const MAIN: Array[Rect2] = [Rect2(-3.45, -14.0, 6.9, 28.7), Rect2(3.4, 1.0, 0.7, 1.5)]
const UPPER: Array[Rect2] = [Rect2(-3.6, -7.5, 7.2, 15.9), Rect2(-2.1, 8.4, 5.7, 3.0)]
const STAIRS := Rect2(-3.2, 8.4, 1.1, 4.9)
## The hull below the main deck stops swimmers: half width, ends along z, height.
const HULL := Vector4(3.5, -10.5, 11.0, 1.7)
## The same hull for the waves (length, width, draught in m); its bow lies at -z.
const WAVES := Vector3(28.5, 7.0, 1.0)


## Pier origins (bank edge at water height) on the map.
static func piers() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	if map == null:
		return out
	for p: Dictionary in map.props:
		if str(p["typ"]) == PROP:
			var turn := Basis(Vector3.UP, deg_to_rad(float(p["rot"])))
			var at := Vector3(float(p["x"]), 0.0, float(p["z"]))
			var out_there := WaterQuery.at(at + turn * BERTH)
			at.y = out_there.level if out_there.wet() else LEVEL
			out.append(Transform3D(turn, at))
	return out


static func ship_at(pier: Transform3D) -> Transform3D:
	return pier * Transform3D(Basis(Vector3.UP, BERTH_TURN), BERTH)


## [param buildings] and the ships, as the shops and pubs take them ([ShopMap]).
static func with_ships(buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var out := buildings.duplicate()
	for pier: Transform3D in piers():
		var p := GlbPlacement.new()
		p.group = MODEL.get_slice("/", 0)
		p.model = MODEL.get_slice("/", 1)
		p.transform = ship_at(pier)
		out.append(p)
	return out


## Height of the bank above the water at the foot of the gangway of [param pier].
static func bank(pier: Transform3D, ground: Callable) -> float:
	var foot := pier * Vector3(0.0, 0.0, GANGWAY_M)
	return float(ground.call(foot.x, foot.z)) - pier.origin.y


## Floors and solid parts of all ships; [param ground]: `func(x, z) -> float`.
static func raise(solids: SolidWorld, ground: Callable) -> void:
	WalkDecks.clear()
	for pier: Transform3D in piers():
		var ship := ship_at(pier)
		WalkDecks.add(pier, JETTY, PIER_Y, PIER_Y)
		WalkDecks.add(pier, PLATFORM, PIER_Y, PIER_Y)
		WalkDecks.add(pier, RAMP, PIER_Y, bank(pier, ground))
		for r: Rect2 in MAIN:
			WalkDecks.add(ship, r, MAIN_Y, MAIN_Y)
		for r: Rect2 in UPPER:
			WalkDecks.add(ship, r, UPPER_Y, UPPER_Y)
		WalkDecks.add(ship, STAIRS, UPPER_Y, MAIN_Y)
		if solids != null:
			_solids(solids, pier, ship)


static func _solids(solids: SolidWorld, pier: Transform3D, ship: Transform3D) -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOLIDS))
	var parts: Dictionary = raw if raw is Dictionary else {}
	var spots := {MODEL: ship, PIER: pier}
	for key: String in spots:
		var xf: Transform3D = spots[key]
		for l: Array in parts.get(key.get_slice("/", 1), []):
			var line := PackedVector3Array(
				[xf * Vector3(l[0], l[5], l[1]), xf * Vector3(l[2], l[5], l[3])]
			)
			solids.add_line(line, float(l[6]), float(l[4]))
	var keel := PackedVector3Array(
		[ship * Vector3(0.0, 0.0, HULL.y), ship * Vector3(0.0, 0.0, HULL.z)]
	)
	solids.add_line(keel, HULL.w, HULL.x)
