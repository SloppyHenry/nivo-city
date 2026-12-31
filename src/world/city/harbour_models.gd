class_name HarbourModels
extends RefCounted
## Models of the harbour whose ground one walks on: quays that are no walls, buildings on a
## platform of their own, jetties over the water. A map places them like houses
## ([BuildingOverrides]); their footprint in the city are the walls alone. The same on the server.

const CRUISE := "hafen/harbor_cruise_pier"
const FERRY := "hafen/harbor_ferry_terminal"
const LIGHTHOUSE := "hafen/harbor_lighthouse"
const RESCUE := "wachen/harbor_water_rescue"
const MARINA := "hafen/harbor_marina"
## Footbridge over the canal, 12 m of water; its path runs along z.
const CANAL_BRIDGE := "hafen/kanalbruecke"
## Ships and boats lie at the quays like houses, their waterline at the origin.
const AFLOAT: PackedStringArray = ["fahrzeuge/ship_", "fahrzeuge/boat_"]

## Furniture (and its seats) within a box of the model, moved by a vector: the bar in the
## cruise terminal left no way to the stairs up to the viewing deck.
const MOVED: Dictionary[String, Array] = {
	CRUISE: [AABB(Vector3(-1.4, 4.7, 16.2), Vector3(4.2, 2.2, 1.5)), Vector3(-0.3, 0.0, 0.0)]
}
## Quay modules: only what stands on them is in the way ([SolidShapes]).
const QUAYS: PackedStringArray = [
	"hafen/harbor_mod_kai_12m", "hafen/harbor_mod_pier_12m", CANAL_BRIDGE
]
## Cranes and stacks beside the quays: no houses either.
const EQUIPMENT: PackedStringArray = [
	"hafen/hafenkran", "industrie/portalkran", "industrie/containerstapel"
]
## Outer walls of the buildings (model space, xz), the footprint in the city.
const WALLS: Dictionary[String, Rect2] = {
	CRUISE: Rect2(-15.5, 9.25, 32.0, 10.5),
	FERRY: Rect2(-19.5, 17.0, 9.0, 7.0),
	LIGHTHOUSE: Rect2(-7.5, -3.75, 14.25, 7.0),
	RESCUE: Rect2(-9.0, 0.0, 18.0, 14.0),
	MARINA: Rect2(0.0, 7.0, 12.25, 9.5),
}
## Paved ground around the walls (model space, xz): no grass there.
const PLATFORMS: Dictionary[String, Rect2] = {
	CRUISE: Rect2(-23.0, 0.0, 46.0, 25.0),
	FERRY: Rect2(-20.0, 0.0, 40.0, 26.0),
	LIGHTHOUSE: Rect2(-16.5, -11.5, 29.0, 23.0),
	RESCUE: Rect2(-9.5, -1.5, 19.5, 18.0),
	MARINA: Rect2(-21.0, 5.0, 37.0, 14.5),
}
## The ramp of the ferry terminal is turned up by this angle.
const RAMP := deg_to_rad(5.0)
## Height of a model above the quay in m. The jetty of the lighthouse lies on the land, the
## pontoons of the marina swim just above the water.
const LIFTS: Dictionary[String, float] = {LIGHTHOUSE: -1.2, MARINA: 1.1}
## Upper end of the gangway to a raised jetty (model space); it runs down along +z.
const GANGWAYS: Dictionary[String, Vector3] = {MARINA: Vector3(-12.0, 0.0, 17.4)}
## Floors over water or rock: [rectangle in model space, turn of its slope in degrees, height at
## the start, height at the end]. The slope runs along +z of the turned rectangle.
const DECKS: Dictionary[String, Array] = {
	LIGHTHOUSE:
	[
		[Rect2(-16.45, -7.7, 6.5, 2.2), 0.0, 1.25, 1.25],
		[Rect2(5.5, -10.0, 2.2, 2.5), 90.0, 1.25, 2.75],
		[Rect2(-7.55, -7.7, 14.0, 5.0), 0.0, 2.75, 2.75],
	],
	RESCUE: [[Rect2(2.0, 16.4, 3.0, 15.1), 0.0, 0.0, 0.0]],
	CANAL_BRIDGE:
	[
		[Rect2(-2.3, -7.0, 4.6, 1.0), 0.0, 0.02, 0.06],
		[Rect2(-2.3, -6.0, 4.6, 12.0), 0.0, 0.06, 0.06],
		[Rect2(-2.3, 6.0, 4.6, 1.0), 0.0, 0.06, 0.02],
	],
	MARINA:
	[
		[Rect2(-20.4, 5.6, 17.8, 12.0), 0.0, 0.0, 0.0],
		[Rect2(-3.2, 4.2, 18.7, 14.8), 0.0, 0.0, 0.0],
		[Rect2(-12.9, 17.3, 1.8, 4.2), 0.0, 0.0, -1.1],
		[Rect2(-9.9, -0.8, 1.8, 6.5), 0.0, -1.0, 0.0],
		[Rect2(-16.0, -2.5, 36.0, 2.3), 0.0, -1.0, -1.0],
		[Rect2(-13.2, -14.6, 1.9, 12.2), 0.0, -1.0, -1.0],
		[Rect2(1.9, -14.6, 2.2, 12.2), 0.0, -1.0, -1.0],
		[Rect2(17.6, -14.6, 2.2, 12.2), 0.0, -1.0, -1.0],
	],
}
## What else blocks the way, besides the footprint: ticket booths and the gantry of the ramp, the
## edge of the marina's platform toward the quay beside the gangway.
const BLOCKS: Dictionary[String, Array] = {
	MARINA:
	[
		Rect2(-20.4, 17.4, 7.5, 0.2),
		Rect2(-11.1, 17.4, 7.9, 0.2),
		Rect2(-3.2, 18.8, 18.7, 0.2),
	],
	FERRY:
	[
		Rect2(3.6, 12.5, 1.6, 4.5),
		Rect2(-1.4, 12.5, 1.6, 4.5),
		Rect2(-6.4, 12.5, 1.6, 4.5),
		Rect2(2.5, -3.4, 2.6, 2.6),
		Rect2(14.9, -3.4, 2.6, 2.6),
	],
}


static func is_quay(key: String) -> bool:
	return QUAYS.has(key)


static func is_equipment(key: String) -> bool:
	return QUAYS.has(key) or EQUIPMENT.has(key) or is_afloat(key)


static func is_afloat(key: String) -> bool:
	for kind: String in AFLOAT:
		if key.begins_with(kind):
			return true
	return false


static func lift(key: String) -> float:
	return WorldGround.Y_WATER if is_afloat(key) else float(LIFTS.get(key, 0.0))


## Raises the ramp of the ferry terminal out of the water: the model counts with a level 1.3 m
## lower. [param root]: the instantiated model.
static func pose(key: String, root: Node3D) -> void:
	if key != FERRY:
		return
	var ramp := root.find_child("*_rampe", true, false) as Node3D
	if ramp != null:
		ramp.rotation.x += RAMP


## Where the piece at [param at] in the house [param key] stands ([constant MOVED]).
static func moved(key: String, at: Vector3) -> Vector3:
	var rule: Array = MOVED.get(key, [])
	return at + rule[1] if not rule.is_empty() and (rule[0] as AABB).has_point(at) else at


## [param groups] ([method HouseList.read]) of the house [param key] in their places.
static func furnished(key: String, groups: Array[Dictionary]) -> Array[Dictionary]:
	if MOVED.has(key):
		for g: Dictionary in groups:
			var xfs: Array[Transform3D] = g["xfs"]
			for i: int in xfs.size():
				xfs[i].origin = moved(key, xfs[i].origin)
	return groups


## Floors and further solid parts of the harbour models among [param placed].
static func raise(solids: SolidWorld, placed: Array[GlbPlacement]) -> void:
	for p: GlbPlacement in placed:
		var key := YardModels.key_of(p)
		for d: Array in DECKS.get(key, []):
			var turned := (
				p.transform * Transform3D(Basis(Vector3.UP, deg_to_rad(d[1])), Vector3.ZERO)
			)
			WalkDecks.add(turned, d[0], d[2], d[3])
		if solids == null:
			continue
		for r: Rect2 in BLOCKS.get(key, []):
			solids.add_outline(BuildingOverrides.footprint_of(p.transform, r))


## Outlines (xz) of the paved ground of [param placed].
static func lots(placed: Array[GlbPlacement]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for p: GlbPlacement in placed:
		var key := YardModels.key_of(p)
		if PLATFORMS.has(key):
			out.append(BuildingOverrides.footprint_of(p.transform, PLATFORMS[key]))
	return out
