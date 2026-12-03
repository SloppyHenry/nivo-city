class_name InteriorModel
extends RefCounted
## Daten eines betretbaren Modells (GI.7): Metadaten, Innen-Meshes, Lichter
## und Etagendaten. Threadfest: [method from_scene] und [method floor_data]
## laufen im Hintergrund (keine Nodes im Baum, nur Ressourcen). Materialien
## werden hier NIE angelegt oder geändert: Godot sperrt dabei einen globalen
## Material-Mutex und wartet auf den Hauptthread (Verklemmung). Die
## Innen-Materialien setzt [InteriorRoom] im Hauptthread ([InteriorLook]).

## GLB-Lichter tragen Blender-Watt (Energie ~3000, Reichweite 4096 m): Farbe bleibt, Stärke wird normiert.
const LIGHT_ENERGY := 0.8
const LIGHT_RANGE := 6.0
const MAX_LIGHTS := 8
## Füll-Licht je Raum, damit unbeleuchtete Ecken nicht schwarz sind.
const FILL_ENERGY := 0.4
const FILL_RANGE := 7.0
## Wohnungs-Steckplätze: kleine Räume, also schwächer und kürzer.
const SLOT_ENERGY := 0.35
const SLOT_RANGE := 4.0

var key := ""
var entry: Dictionary = {}
var floors := 1
## Grundriss-Box des Innenlebens (Modell-lokal).
var bounds := AABB()
var floor_height := 3.0
## Kabinenmitten der Aufzüge (Godot lokal, y = 0).
var lifts: Array[Vector3] = []
## Aufzug: Kabine und ein Türflügel aus dem GLB (liegen dort im Ursprung),
## Blickrichtung der Kabinentür je Aufzug (zum nächsten Raum, xz).
var lift_cab: ArrayMesh = null
var lift_door: ArrayMesh = null
var lift_facing: Array[Vector3] = []
var _inner: ArrayMesh = null
var _shell: ArrayMesh = null
var _extra: Array[ArrayMesh] = []
## Flächen von _inner/_shell/_extra einmal im Speicher ([method InteriorMesh.surfaces]):
## Der Etagenbau liest nur noch diese Kopien, nie den RenderingServer.
var _inner_s: Array = []
var _shell_s: Array = []
var _extra_s: Array = []
var _rooms: Array = []
## Lichter als {"pos": Vector3, "farbe": Color}.
var _lights: Array[Dictionary] = []


## Modell aus der geladenen Szene; null ohne Szene.
static func from_scene(
	model_key: String, scene: PackedScene, catalog_entry: Dictionary
) -> InteriorModel:
	if scene == null:
		return null
	var m := InteriorModel.new()
	m.key = model_key
	m.entry = catalog_entry
	var root := scene.instantiate() as Node3D
	m._read_meta(GlbMeta.extras(root))
	for mesh: ArrayMesh in InteriorMesh.all_meshes(root):
		if not String(mesh.resource_name).ends_with("_fern"):
			m.bounds = (
				mesh.get_aabb()
				if m.bounds.size == Vector3.ZERO
				else m.bounds.merge(mesh.get_aabb())
			)
	m._inner = InteriorMesh.part(root, InteriorMesh.INNEN)
	m._shell = InteriorMesh.part(root, InteriorMesh.AUSSEN)
	if m._inner == null:  # Nur-Innen-Modell (Wohnung)
		m._extra = InteriorMesh.all_meshes(root)
	m._inner_s = InteriorMesh.surfaces(m._inner)
	m._shell_s = InteriorMesh.surfaces(m._shell)
	for mesh: ArrayMesh in m._extra:
		m._extra_s.append(InteriorMesh.surfaces(mesh))
	m.lift_cab = InteriorMesh.part(root, "_kabine_1")
	m.lift_door = InteriorMesh.part(root, "_lifttuer_e0_1_l")
	m._face_lifts()
	for node: Node in root.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		m._lights.append({"pos": _local_pos(root, light), "farbe": light.light_color})
	root.free()
	return m


## Sonderort mit Blende (Gefängnis, Gericht, Wohnung) statt nahtlos.
func is_instance() -> bool:
	return bool(entry.get("instanz", false))


## Etagendaten {etage, meshes, formen, lichter, dreiecke, ms}. [with_shell]:
## Außenhülle auch zeichnen (Instanz); sonst nur als Kollision.
func floor_data(index: int, with_shell: bool) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	index = clampi(index, 0, floors - 1)
	var y0 := index * floor_height
	var y1 := y0 + floor_height if floors > 1 else 1000.0
	var visual: Array[ArrayMesh] = []
	var solid := []
	var tris := 0
	for pair: Array in _parts(with_shell):
		var cut := pair[1] as Array if floors == 1 else InteriorMesh.slice_surfaces(pair[1], y0, y1)
		solid.append(cut)
		if bool(pair[0]) and not cut.is_empty():
			visual.append(InteriorMesh.to_mesh(cut))
			tris += InteriorMesh.surface_triangles(cut)
	var doors: Array = entry.get("tueren", []) if index == 0 else []
	var faces := InteriorCollision.faces_of(solid, doors, _door_floor())
	# Hülle dieser Etage zum Zeichnen, solange die Figur drin ist (die Stadt-Hülle
	# ist dann aus). Nicht in Instanzen, dort steckt sie schon in [visual].
	var shell_parts: Array[ArrayMesh] = []
	if _shell != null and not with_shell:
		shell_parts.append(InteriorMesh.to_mesh(solid[1 if _inner != null else 0]))
	return {
		"etage": index,
		"meshes": visual,
		"huelle": shell_parts,
		"formen": [InteriorCollision.shape(faces)] as Array[Shape3D],
		"lichter": _floor_lights(index, y0, y1),
		"dreiecke": tris,
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0,
	}


func floor_y(index: int) -> float:
	return index * floor_height + 0.3


## Paare [zeichnen?, Flächen]: innen beides, Hülle nur in Instanzen sichtbar.
func _parts(with_shell: bool) -> Array[Array]:
	var out: Array[Array] = []
	if _inner != null:
		out.append([true, _inner_s])
	if _shell != null:
		out.append([with_shell, _shell_s])
	for surfs: Array in _extra_s:
		out.append([true, surfs])
	return out


## Höhe des Innenbodens an den Türen (oberstes Bodenmaß der Räume, Etage 0).
func _door_floor() -> float:
	var top := 0.0
	for r: Variant in _rooms:
		if int((r as Dictionary).get("etage", 0)) == 0:
			top = maxf(top, float((r as Dictionary).get("boden_z", 0.0)))
	return top


## Kabinentür zeigt zum nächsten Raum der Etage 0, der den Aufzug nicht enthält.
func _face_lifts() -> void:
	for l: Vector3 in lifts:
		var best := Vector3.FORWARD
		var best_d := INF
		for r: Variant in _rooms:
			var c := _room_center(r as Dictionary)
			var d := Vector2(c.x - l.x, c.z - l.z)
			if (
				int((r as Dictionary).get("etage", 0)) != 0
				or d.length() < 0.8
				or d.length() >= best_d
			):
				continue
			best_d = d.length()
			best = Vector3(signf(d.x), 0, 0) if absf(d.x) > absf(d.y) else Vector3(0, 0, signf(d.y))
		lift_facing.append(best)


static func _room_center(room: Dictionary) -> Vector3:
	var xs: Array = room.get("x", [0.0, 0.0])
	var ys: Array = room.get("y", [0.0, 0.0])
	return Vector3((float(xs[0]) + float(xs[1])) * 0.5, 0.0, -(float(ys[0]) + float(ys[1])) * 0.5)


## Lichtliste der Etage: GLB-Lichter im Band (normiert) und Füll-Licht je Raum.
func _floor_lights(index: int, y0: float, y1: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in _lights:
		var y := (l["pos"] as Vector3).y
		if y >= y0 and y <= y1 and out.size() < MAX_LIGHTS:
			(
				out
				. append(
					{
						"pos": l["pos"],
						"farbe": l["farbe"],
						"energie": l.get("energie", LIGHT_ENERGY),
						"weite": l.get("weite", LIGHT_RANGE),
					}
				)
			)
	for r: Variant in _rooms:
		var room := r as Dictionary
		if floors > 1 and int(room.get("etage", 0)) != index:
			continue
		var p := _room_center(room) + Vector3(0, float(room.get("boden_z", 0.25)) + 2.0, 0)
		out.append(
			{"pos": p, "farbe": NeonPalette.LAMP_WARM, "energie": FILL_ENERGY, "weite": FILL_RANGE}
		)
	return out


func _read_meta(ex: Dictionary) -> void:
	floor_height = float(ex.get("etagenhoehe_m", 3.0))
	floors = 1 if bool(entry.get("ganz", false)) else maxi(int(ex.get("etagen", 1)), 1)
	var rooms: Variant = _json(ex, "raeume")
	_rooms = rooms as Array if rooms is Array else []
	if _rooms.is_empty():  # Wohnungen: ein Raum über das ganze Modell
		var hx := float(ex.get("breite_m", 4.0)) * 0.5
		var hz := float(ex.get("tiefe_m", 4.0)) * 0.5
		_rooms = [{"etage": 0, "x": [-hx, hx], "y": [-hz, hz], "boden_z": 0.05}]
	_read_slots(_json(ex, "licht_slots_json"), float(ex.get("hoehe_raum_m", 2.6)))
	var raw: Variant = _json(ex, "aufzuege")
	if raw is Array:
		for l: Variant in raw:
			var d := l as Dictionary
			lifts.append(Vector3(float(d.get("x", 0.0)), 0.0, -float(d.get("y", 0.0))))


## Wohnungen: Lichtsteckplätze (Blender x/y, ohne z = unter der Decke) als warme Lampen.
func _read_slots(slots: Variant, ceiling: float) -> void:
	if not slots is Array:
		return
	for sl: Variant in slots:
		var d := sl as Dictionary
		var z: Variant = d.get("z_m")
		var y := float(z) if z != null else ceiling - 0.35
		var pos := Vector3(float(d.get("x_m", 0.0)), y, -float(d.get("y_m", 0.0)))
		_lights.append(
			{
				"pos": pos,
				"farbe": NeonPalette.LAMP_WARM,
				"energie": SLOT_ENERGY,
				"weite": SLOT_RANGE
			}
		)


static func _json(ex: Dictionary, field: String) -> Variant:
	var raw: Variant = ex.get(field, "")
	if typeof(raw) != TYPE_STRING or (raw as String).is_empty():
		return raw
	return JSON.parse_string(raw as String)


## Lage von [node] relativ zu [root] (ohne Baum: Kette der Eltern).
static func _local_pos(root: Node3D, node: Node3D) -> Vector3:
	var xf := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf.origin
