extends SceneTree
## Headless-Godot-Server für den Bepflanzungs-Editor (tools/strassen_editor).
## Liest JSON-Zeilen von stdin, schreibt "@@<json>" nach stdout.

const PLAN_PATH := "res://resources/city/street_plan.json"
## Lesepuffer je Zeile; kleine Puffer machen jede Anfrage Sekunden langsam.
const STDIN_BUFFER := 8 * 1024 * 1024

var _plan: StreetPlanData
var _graph: StreetGraph
var _buildings: Array[GlbPlacement] = []
var _mask: GreeneryMask
## Änderungszeiten von Straßen-Overrides und Gebäudedatei beim letzten Laden.
var _stand := ""


func _initialize() -> void:
	_load_city()
	_serve()


## Netz, Gebäude (Generator + Editor) und Sperrmaske wie im Spiel berechnen.
func _load_city() -> void:
	_plan = StreetPlanData.load_file(PLAN_PATH, GroundHeight.new())
	_graph = StreetGraph.build(_plan)
	_buildings = CityBuildings.plan_all(PLAN_PATH)
	_mask = GreeneryPlacements.mask_for(_graph, _buildings)
	_mask.add_plan_paths(_plan)
	_stand = _current_stand()


## Hat der Editor seit dem Laden Straßen oder Gebäude geändert?
func _current_stand() -> String:
	var out := ""
	for path: String in [
		StreetOverrides.path_for(PLAN_PATH), BuildingOverrides.path_for(PLAN_PATH)
	]:
		out += "%d;" % FileAccess.get_modified_time(ProjectSettings.globalize_path(path))
	return out


func _serve() -> void:
	while true:
		var line := OS.read_string_from_stdin(STDIN_BUFFER)
		if line == "":
			break
		line = line.strip_edges()
		if line == "":
			continue
		var req: Variant = JSON.parse_string(line)
		if not (req is Dictionary):
			_reply({"error": "kein JSON"})
			continue
		var d: Dictionary = req
		if _current_stand() != _stand:
			_load_city()
		var cmd := str(d.get("cmd", ""))
		match cmd:
			"katalog":
				_antw_katalog()
			"grundrisse":
				_antw_grundrisse()
			"generieren":
				_antw_generieren(d)
			"frei":
				_antw_frei(d)
			"ende":
				_reply({"ok": true})
				break
			_:
				_reply({"error": "unbekannter Befehl"})
	quit()


func _reply(obj: Variant) -> void:
	print("@@" + JSON.stringify(obj, "", false))


func _antw_katalog() -> void:
	var tabs := GreeneryCatalog.tabs()
	var labels := {}
	for key: Variant in GreeneryCatalog.all_keys():
		labels[str(key)] = GreeneryCatalog.label_of(str(key))
	_reply({"tabs": tabs, "labels": labels, "presets": GreeneryGenerator.PRESETS})


func _antw_grundrisse() -> void:
	var polys: Array = []
	for b: GlbPlacement in _buildings:
		if b.footprint.size() < 3:
			continue
		var pts: Array = []
		for v: Vector2 in b.footprint:
			pts.append([_r01(v.x), _r01(v.y)])
		polys.append(pts)
	_reply({"polys": polys})


func _antw_generieren(d: Dictionary) -> void:
	var areas: Array = d.get("areas", [])
	var out: Array = []
	for a: Variant in areas:
		if a is Dictionary:
			out.append(
				GreeneryGenerator.generate(a as Dictionary, _mask, GreeneryPlacements.MARGIN)
			)
	_reply({"areas": out})


func _antw_frei(d: Dictionary) -> void:
	var pts: Array = d.get("points", [])
	var frei: Array = []
	for p: Variant in pts:
		if p is Array and (p as Array).size() >= 2:
			var arr: Array = p
			var v := Vector2(float(arr[0]), float(arr[1]))
			frei.append(_mask.is_free(v, 0.5))
	_reply({"frei": frei})


static func _r01(x: float) -> float:
	return round(x * 10.0) / 10.0
