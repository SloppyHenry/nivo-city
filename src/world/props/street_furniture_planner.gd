class_name StreetFurniturePlanner
extends RefCounted
## Verteilt Straßenmöbel entlang der Gehweg-Graph-Kanten – rein, testbar (A1.3).
##
## Die Möbel stehen 0,5 m vom Bordstein (auf der Gehwegmittellinie minus
## (sidewalk_width/2 - 0,5) zur Fahrbahn), die Schauseite zeigt zur Straße.
## Verboten: Überweg-Kanten und Überweg-Flächen, Fahrbahn, 3 m um Laternen
## und Ampeln, 2,5 m vor Hauseingängen (Grundstückkante zur Straße).
## Dichte je Zone: Kern dicht und bunt, Vorort spärlich, Industrie nur
## Hydrant und Poller, Park nur Bank und Eimer.
## Deterministisch über den übergebenen Zufallsgenerator.


## Ein Möbelstück: GLB-Name, Fußpunkt und Blickrichtung (zur Straße).
class FurnitureSpec:
	extends RefCounted
	## GLB-Dateiname ohne Endung, z. B. "parkbank".
	var prop: String = ""
	## Fußpunkt auf dem Gehweg, y = Bordsteinhöhe.
	var position: Vector3 = Vector3.ZERO
	## Richtung, in die die Schauseite (lokal -Z) zeigt: zur Fahrbahn.
	var facing: Vector3 = Vector3(0.0, 0.0, -1.0)


## Abstand des Möbels vom Bordstein.
const CURB_OFFSET: float = 0.5
## Mindestabstand zu Laternen und Ampeln.
const LIGHT_CLEARANCE: float = 3.0
## Mindestabstand vor Hauseingängen.
const ENTRANCE_CLEARANCE: float = 2.5
## Umkreis um Überwege, in dem keine Möbel stehen.
const CROSSWALK_CLEARANCE: float = 1.0
## Abstand zu den Kantenenden, an dem die Reihe beginnt/endet.
const EDGE_MARGIN: float = 1.0
## Schrittweite entlang einer Kante; je Schritt höchstens ein Möbel
## (sonst explodiert die Zahl der GLB-Instanzen, A1.4).
const PROP_STEP: float = 7.0
## Toleranz bei Kantenvergleichen.
const EPS: float = 0.01
## Halbe Werte für Mitten.
const HALF: float = 0.5
## Verkehrszeichen-Varianten für den Typ "schild".
const SIGN_VARIANTS: PackedStringArray = [
	"schild_stop", "schild_tempo30", "schild_vorfahrt", "schild_parken"
]


## Laufzeitkontext für die Platzierung: Netz, Sperrpunkte, Eingänge.
class Ctx:
	extends RefCounted
	var network: RoadNetwork
	var lamps: Array[Vector3] = []
	var lights: Array[Vector3] = []
	var entrances: Array[Vector2] = []


## Verteilt alle Möbel und liefert die Baupläne.
## [lamps] sind die Laternen-Fußpunkte, [lights] die Ampel-Positionen.
static func plan(
	network: RoadNetwork,
	graph: SidewalkGraph,
	lamps: Array[Vector3],
	lights: Array[Vector3],
	rng: RandomNumberGenerator
) -> Array[FurnitureSpec]:
	var ctx := Ctx.new()
	ctx.network = network
	ctx.lamps = lamps
	ctx.lights = lights
	ctx.entrances = _entrances(network)
	var specs: Array[FurnitureSpec] = []
	for a: int in graph.nodes.size():
		for b: int in graph.neighbors[a]:
			if b <= a or graph.crossing_between(a, b) >= 0:
				continue
			_walk_edge(ctx, graph, a, b, rng, specs)
	_walk_industry_roads(ctx, rng, specs)
	return specs


## Industriegebiete haben keine Gehwege: Hydrant und Poller stehen direkt
## 0,5 m hinter dem Bordstein entlang der Straßen.
static func _walk_industry_roads(
	ctx: Ctx, rng: RandomNumberGenerator, specs: Array[FurnitureSpec]
) -> void:
	var network: RoadNetwork = ctx.network
	var off: float = network.config.road_half_width + CURB_OFFSET
	var table: Dictionary = _zone_props().get(ZoneMap.Zone.INDUSTRY, {})
	for x: float in network.road_lines_x:
		_walk_road_line(ctx, table, true, x, off, rng, specs)
	for z: float in network.road_lines_z:
		_walk_road_line(ctx, table, false, z, off, rng, specs)


## Eine Straßenlinie entlanglaufen und Industrie-Möbel setzen.
static func _walk_road_line(
	ctx: Ctx,
	table: Dictionary,
	along_z: bool,
	line: float,
	off: float,
	rng: RandomNumberGenerator,
	specs: Array[FurnitureSpec]
) -> void:
	var network: RoadNetwork = ctx.network
	var limit: float = network.config.half_extent - EDGE_MARGIN
	var t: float = -limit + rng.randf() * PROP_STEP
	while t <= limit:
		for side: float in [-1.0, 1.0]:
			var p := Vector2(line + side * off, t) if along_z else Vector2(t, line + side * off)
			if _zone_at(network, p) != ZoneMap.Zone.INDUSTRY or not _allowed(ctx, p):
				continue
			var prop: String = _pick_prop(table, rng)
			if prop != "":
				var facing := Vector2(-side, 0.0) if along_z else Vector2(0.0, -side)
				specs.append(_spec(prop, p, facing, 0.0, rng))
		t += PROP_STEP


## Alle Kanten außer Überwege ablaufen und Möbel setzen.
static func _walk_edge(
	ctx: Ctx,
	graph: SidewalkGraph,
	a: int,
	b: int,
	rng: RandomNumberGenerator,
	specs: Array[FurnitureSpec]
) -> void:
	var network: RoadNetwork = ctx.network
	var pa: Vector2 = graph.nodes[a]
	var pb: Vector2 = graph.nodes[b]
	var dir: Vector2 = (pb - pa).normalized()
	var perp := (
		Vector2(-dir.y, dir.x)
		* _toward_road_sign(network, pa + dir * HALF * pa.distance_to(pb), dir)
	)
	var offset: float = network.config.sidewalk_width * HALF - CURB_OFFSET
	var zone: int = _zone_at(network, pa + perp)
	var table: Dictionary = _zone_props().get(zone, {})
	var length: float = pa.distance_to(pb)
	var t: float = EDGE_MARGIN + rng.randf() * PROP_STEP * HALF
	while t < length - EDGE_MARGIN:
		var p: Vector2 = pa + dir * t + perp * offset
		var prop: String = _pick_prop(table, rng)
		if prop != "" and _allowed(ctx, p):
			specs.append(_spec(prop, p, perp, network.config.curb_height, rng))
		t += PROP_STEP


## Aus der Zonen-Tabelle höchstens einen Typ würfeln (Reihenfolge der
## Tabelle, erste bestandene Chance gewinnt); "" = keiner dieser Schritt.
static func _pick_prop(table: Dictionary, rng: RandomNumberGenerator) -> String:
	for prop: String in table:
		if rng.randf() < float(table[prop]):
			return prop
	return ""


## Ein Bauplan für ein Möbel an [p] mit Blickrichtung [facing].
static func _spec(
	prop: String, p: Vector2, facing: Vector2, curb_y: float, rng: RandomNumberGenerator
) -> FurnitureSpec:
	var spec := FurnitureSpec.new()
	spec.prop = (
		SIGN_VARIANTS[rng.randi_range(0, SIGN_VARIANTS.size() - 1)] if prop == "schild" else prop
	)
	spec.position = Vector3(p.x, curb_y, p.y)
	spec.facing = Vector3(facing.x, 0.0, facing.y)
	return spec


## Darf an [p] ein Möbel stehen? Nicht auf Fahrbahn/Überweg, nicht an
## Laternen, Ampeln oder Eingängen.
static func _allowed(ctx: Ctx, p: Vector2) -> bool:
	var network: RoadNetwork = ctx.network
	var hw: float = network.config.road_half_width
	for x: float in network.road_lines_x:
		if absf(p.x - x) <= hw:
			return false
	for z: float in network.road_lines_z:
		if absf(p.y - z) <= hw:
			return false
	for cw: Rect2 in network.crosswalks:
		if cw.grow(CROSSWALK_CLEARANCE).has_point(p):
			return false
	for lamp: Vector3 in ctx.lamps:
		if Vector2(lamp.x, lamp.z).distance_squared_to(p) < LIGHT_CLEARANCE * LIGHT_CLEARANCE:
			return false
	for light: Vector3 in ctx.lights:
		if Vector2(light.x, light.z).distance_squared_to(p) < LIGHT_CLEARANCE * LIGHT_CLEARANCE:
			return false
	for e: Vector2 in ctx.entrances:
		if e.distance_squared_to(p) < ENTRANCE_CLEARANCE * ENTRANCE_CLEARANCE:
			return false
	return true


## Hauseingänge: Mitten der Grundstückkanten, die an einen Gehweg grenzen.
static func _entrances(network: RoadNetwork) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	var d: float = network.config.road_half_width + network.config.sidewalk_width
	for lot: Rect2 in network.building_lots:
		var c: Vector2 = lot.get_center()
		_check_edge(network, pts, Vector2(c.x, lot.position.y), d, true)
		_check_edge(network, pts, Vector2(c.x, lot.end.y), d, true)
		_check_edge(network, pts, Vector2(lot.position.x, c.y), d, false)
		_check_edge(network, pts, Vector2(lot.end.x, c.y), d, false)
	return pts


## Liegt die Grundstückkante [m] an einem Gehweg (Abstand d zur Straße)?
static func _check_edge(
	network: RoadNetwork, pts: Array[Vector2], m: Vector2, d: float, is_z_edge: bool
) -> void:
	var lines: Array[float] = network.road_lines_z if is_z_edge else network.road_lines_x
	for line: float in lines:
		var near: float = (m.y if is_z_edge else m.x) - line
		if absf(absf(near) - d) < EPS:
			pts.append(m)
			return


## Zone am Punkt; ohne Zonenkarte überall Kern (dicht).
static func _zone_at(network: RoadNetwork, p: Vector2) -> int:
	if network.zones == null:
		return ZoneMap.Zone.DOWNTOWN
	return network.zones.zone_at(p)


## Vorzeichen der Senkrechten [perp], die zur nächsten Straße zeigt.
static func _toward_road_sign(network: RoadNetwork, mid: Vector2, dir: Vector2) -> float:
	var perp := Vector2(-dir.y, dir.x)
	var best := 0.0
	var best_d := INF
	for x: float in network.road_lines_x:
		if absf(mid.x - x) < best_d:
			best_d = absf(mid.x - x)
			best = signf(x - mid.x) * perp.x
	for z: float in network.road_lines_z:
		if absf(mid.y - z) < best_d:
			best_d = absf(mid.y - z)
			best = signf(z - mid.y) * perp.y
	return best if best != 0.0 else 1.0


## Chance je Möbel je Zone und Schritt (A1.4: je Kante höchstens ein
## Möbel je PROP_STEP, sonst explodieren die Instanzen): {Zone: {prop: chance}}.
static func _zone_props() -> Dictionary:
	return {
		ZoneMap.Zone.DOWNTOWN:
		{
			"parkbank": 0.30,
			"muelleimer": 0.30,
			"hydrant": 0.10,
			"poller": 0.25,
			"fahrradstaender": 0.15,
			"parkautomat": 0.20,
			"schild": 0.25,
			"strassenschild": 0.12,
			"bushaltestelle": 0.05,
			"telefonzelle": 0.06,
			"litfasssaeule": 0.10,
			"ladesaeule": 0.12,
		},
		ZoneMap.Zone.SUBURB:
		{
			"parkbank": 0.20,
			"muelleimer": 0.20,
			"poller": 0.20,
			"schild": 0.15,
			"strassenschild": 0.12,
			"bushaltestelle": 0.04,
		},
		ZoneMap.Zone.INDUSTRY:
		{
			"hydrant": 0.35,
			"poller": 0.45,
		},
		ZoneMap.Zone.PARK:
		{
			"parkbank": 0.35,
			"muelleimer": 0.25,
		},
	}
