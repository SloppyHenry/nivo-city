class_name IslandPlanner
extends RefCounted
## Setzt die Broadway-Inselgebäude (B22) auf die Inselblöcke ([BlockIslands]).
## Modellrahmen (README des Pakets): Broadway-Kante = Modell-x = 0, läuft nach
## Blender +Y, Gebäude auf +X. Gesucht wird entlang der Broadway-Kante der
## Insel (beide Richtungen, also auch gespiegelt) die Lage, bei der der
## Grundriss ganz im Inselpolygon liegt und der Ursprung der spitzen Ecke am
## nächsten ist. Passt das zugeordnete Modell nicht, kommt das nächstkleinere.
## Rein: Grundrisse kommen als Daten, keine Nodes.

const GROUP := "broadway"
## Broadway-Richtung x = −z/2 + 11 als Einheitsvektor (x, z).
const BROADWAY_DIR := Vector2(-0.4472136, 0.8944272)
## Kante gilt als Broadway-Kante bis zu diesem |sin| zur Broadway-Richtung
## (4°: drei Inseln liegen 2,6–3,5° neben der Broadway-Richtung).
const PARALLEL_SIN := 0.07
const MIN_EDGE := 4.0
## Suchschritt und Vorlauf über die Kantenenden hinaus (m).
const STEP := 0.5
const LEAD := 20.0
## Gespiegelte Lagen (scale.x = −1) zeigen die Schriftzüge in Spiegelschrift,
## deshalb aus; dafür gibt es je Modell eine echte Spiegelvariante [MIRROR_SUFFIX]
## (B23: Broadway läuft dort nach Blender −y).
const ALLOW_MIRROR := false
const MIRROR_SUFFIX := "_l"
## Erlaubte Fläche außerhalb der Insel (Rundungsreste, m²).
const TOL_AREA := 0.5
## Fallback-Reihenfolge, groß nach klein; je Eintrag wird auch die
## Spiegelvariante (+ [MIRROR_SUFFIX]) probiert.
const CHAIN: PackedStringArray = [
	"insel_keil_l",
	"insel_trapez_l",
	"insel_trapez_ms",
	"insel_trapez_m",
	"insel_trapez_s",
	"insel_keil_m",
	"insel_keil_s",
	"insel_flach",
	"insel_flach_s",
]
## Aufsätze reihum für Gebäude mit `spitze_anschluss_json`.
const ADDONS: PackedStringArray = [
	"insel_spitze_a",
	"insel_spitze_b",
	"insel_spitze_c",
	"insel_spitze_d",
	"insel_spitze_e",
	"insel_spitze_f"
]


## [footprints]: Modell -> Grundriss (Blender-xy); [anchors]: Modell ->
## Aufsatz-Lage (Godot lokal); [avoid]: Flächen ohne Gebäude (Plätze).
static func plan(
	blocks: Array[BlockFinder.Block],
	footprints: Dictionary,
	anchors: Dictionary,
	avoid: Array[PackedVector2Array]
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for b: BlockFinder.Block in blocks:
		if b.island.is_empty():
			continue
		var p := place_block(b, footprints, avoid)
		if p == null:
			continue
		if anchors.has(p.model):
			p.addon = ADDONS[out.size() % ADDONS.size()]
			if is_mirrored(p.model):
				p.addon += MIRROR_SUFFIX
			p.addon_offset = anchors[p.model]
		out.append(p)
	return out


## Bestes passendes Modell für einen Inselblock; null, wenn keines passt.
static func place_block(
	b: BlockFinder.Block, footprints: Dictionary, avoid: Array[PackedVector2Array]
) -> GlbPlacement:
	var start := CHAIN.find(b.island)
	for i: int in range(maxi(start, 0), CHAIN.size()):
		for model: String in [CHAIN[i], CHAIN[i] + MIRROR_SUFFIX]:
			if not footprints.has(model) or (footprints[model] as PackedVector2Array).is_empty():
				continue
			var p := fit(b, model, footprints[model], avoid)
			if p != null:
				return p
	return null


## Alle Modellnamen (Original und Spiegelvariante) für den Katalog.
static func all_models() -> PackedStringArray:
	var out := PackedStringArray()
	for m: String in CHAIN:
		out.append(m)
		out.append(m + MIRROR_SUFFIX)
	return out


## true für Spiegelvarianten; `insel_keil_l` ist das Original (Größe L).
static func is_mirrored(model: String) -> bool:
	return model.ends_with(MIRROR_SUFFIX) and not CHAIN.has(model)


## Lage von [model] mit Grundriss [foot] in Block [b]; null ohne Passung.
static func fit(
	b: BlockFinder.Block, model: String, foot: PackedVector2Array, avoid: Array[PackedVector2Array]
) -> GlbPlacement:
	var best: GlbPlacement = null
	var best_d := INF
	for frame: Array in edge_frames(b.polygon):
		var start: Vector2 = frame[0]
		var e: Vector2 = frame[1]
		var length: float = frame[3]
		var t := -LEAD
		while t <= length + LEAD:
			var xf := GlbPlacement.frame(start + e * t, frame[2], e, b.base_height)
			var world := GlbPlacement.polygon_to_world(xf, foot)
			var ok := GlbPlacement.outside_area(world, b.polygon) < TOL_AREA
			if ok and not GlbPlacement.overlaps(world, avoid):
				var d := (start + e * t).distance_to(b.tip)
				if d < best_d:
					best_d = d
					best = _make(model, xf, world, b.area_name)
				break
			t += STEP
	return best


## Je Broadway-Kante zwei Rahmen [start, e, n, länge]: e entlang der Kante
## (beide Richtungen), n zeigt ins Innere der Insel.
static func edge_frames(poly: PackedVector2Array) -> Array:
	var out: Array = []
	for i: int in poly.size():
		var a := poly[i]
		var c := poly[(i + 1) % poly.size()]
		var d := c - a
		if d.length() < MIN_EDGE or absf(d.normalized().cross(BROADWAY_DIR)) > PARALLEL_SIN:
			continue
		for pair: Array in [[a, c], [c, a]]:
			var s: Vector2 = pair[0]
			var e: Vector2 = (pair[1] - s).normalized()
			var n := Vector2(-e.y, e.x)
			if not Geometry2D.is_point_in_polygon((a + c) * 0.5 + n * 0.5, poly):
				n = -n
			if ALLOW_MIRROR or GlbPlacement.frame(s, n, e, 0.0).basis.determinant() > 0.0:
				out.append([s, e, n, d.length()])
	return out


static func _make(
	model: String, xf: Transform3D, world: PackedVector2Array, area_name: String
) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = GROUP
	p.model = model
	p.transform = xf
	p.footprint = world
	p.area_name = area_name
	return p
