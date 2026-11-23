class_name HouseSync
extends RefCounted
## Gleicht die Szene ([HouseCells]) mit einer Änderung der Kartendaten ab: aus zwei Zuständen
## ([MapState]) werden gesetzte, entfernte Häuser und Pflanzen unterschieden und nur diese
## in die Zellen eingetragen oder herausgenommen. Gilt gleich für Bauen, Rückgängig und
## Wiederholen. Entfernte Häuser samt Kleinkram bleiben im „Friedhof“, damit Rückgängig sie
## unverändert zurückbringt.

var cells: HouseCells
## Signatur → GlbPlacement der gesetzten Häuser und der Pflanzen aus der Karte.
var _manual := {}
var _green := {}
## Schlüssel → [Haus, Kleinkram-Liste] der entfernten Häuser.
var _grave := {}
var _is_manual := {}


## Verknüpft die Karte mit den Platzierungen der Stadt (einmal beim Start).
func setup(c: HouseCells, map: MapData, city: CityBuildings) -> void:
	cells = c
	for e: Dictionary in map.buildings_placed:
		for p: GlbPlacement in cells.houses_near(Vector2(float(e["x"]), float(e["z"])), 2.0):
			if p.group + "/" + p.model == str(e["key"]) and p.area_name == "HANDARBEIT":
				_manual[house_sig(e)] = p
				_is_manual[p] = true
	for p: GlbPlacement in city.kit:
		if p.area_name == "GREENERY":
			_green[green_sig_of(p)] = p


static func house_sig(e: Dictionary) -> String:
	return "%s|%.2f|%.2f|%.1f" % [e["key"], float(e["x"]), float(e["z"]), float(e["rot"])]


static func green_sig(o: Dictionary) -> String:
	return "%s|%.2f|%.2f" % [o["key"], float(o["x"]), float(o["z"])]


static func green_sig_of(p: GlbPlacement) -> String:
	return "%s/%s|%.2f|%.2f" % [p.group, p.model, p.transform.origin.x, p.transform.origin.z]


static func make_green(o: Dictionary) -> GlbPlacement:
	var key := str(o["key"])
	if not ResourceLoader.exists(BuildingAssets.path(key)):
		return null
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = GreeneryGenerator.to_transform(o)
	p.area_name = "GREENERY"
	return p


## Setzt den Unterschied zwischen den Zuständen [before] und [after] in die Szene um.
func apply(before: Dictionary, after: Dictionary) -> void:
	_diff_placed(before["buildings_placed"], after["buildings_placed"])
	_diff_removed(before["buildings_removed"], after["buildings_removed"])
	_diff_green(before["greenery_objects"], after["greenery_objects"])
	cells.flush()


func _diff_placed(old: Array, now: Array) -> void:
	var old_s := _index(old, house_sig)
	var now_s := _index(now, house_sig)
	for sig: String in old_s:
		if not now_s.has(sig) and _manual.has(sig):
			_bury("m|" + sig, _manual[sig])
			_is_manual.erase(_manual[sig])
			_manual.erase(sig)
	for sig: String in now_s:
		if not old_s.has(sig):
			_add_placed(sig, now_s[sig])


func _add_placed(sig: String, e: Dictionary) -> void:
	var rec: Array = _grave.get("m|" + sig, [])
	var p: GlbPlacement
	var extra: Array[GlbPlacement] = []
	if not rec.is_empty():
		p = rec[0]
		extra.assign(rec[1])
		_grave.erase("m|" + sig)
	else:
		p = BuildingOverrides.to_placement(e, BuildingAssets.rect(str(e["key"])))
		extra = CityBuildings.plan_kit([p]) + CityBuildings.plan_yards([p])
	cells.add_house(p)
	for k: GlbPlacement in extra:
		cells.add_kit(k)
	_manual[sig] = p
	_is_manual[p] = true


func _diff_removed(old: Array, now: Array) -> void:
	var old_s := _index(old, _rem_sig)
	var now_s := _index(now, _rem_sig)
	for sig: String in now_s:
		if not old_s.has(sig):
			_hide_auto(sig, Vector2(float(now_s[sig]["x"]), float(now_s[sig]["z"])))
	for sig: String in old_s:
		if not now_s.has(sig):
			_revive("a|" + sig)


static func _rem_sig(e: Dictionary) -> String:
	return "%.2f|%.2f" % [float(e["x"]), float(e["z"])]


## Das Generatorhaus mit Mittelpunkt bei [c] verschwindet.
func _hide_auto(sig: String, c: Vector2) -> void:
	for p: GlbPlacement in cells.houses_near(c, 40.0):
		if _is_manual.has(p) or p.footprint.is_empty():
			continue
		if (
			BuildingOverrides.centroid_of(p.footprint).distance_to(c)
			<= BuildingOverrides.REMOVE_TOL
		):
			_bury("a|" + sig, p)
			return


func _revive(key: String) -> void:
	var rec: Array = _grave.get(key, [])
	if rec.is_empty():
		return
	_grave.erase(key)
	cells.add_house(rec[0])
	for k: GlbPlacement in rec[1]:
		cells.add_kit(k)


## Haus [p] samt seinem Kleinkram aus den Zellen nehmen.
func _bury(key: String, p: GlbPlacement) -> void:
	var kit := kit_of(p)
	cells.remove_house(p)
	for k: GlbPlacement in kit:
		cells.remove_kit(k)
	_grave[key] = [p, kit]


## Dachteile und Vorgärten, die zu [p] gehören (Pflanzen der Karte nicht).
func kit_of(p: GlbPlacement) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	if p.footprint.size() < 3:
		return out
	var c := BuildingOverrides.centroid_of(p.footprint)
	var grown := Geometry2D.offset_polygon(p.footprint, p.setback + 2.0)
	if grown.is_empty():
		return out
	for k: GlbPlacement in cells.kit_near(c, 60.0):
		if k.area_name == "GREENERY":
			continue
		if Geometry2D.is_point_in_polygon(
			Vector2(k.transform.origin.x, k.transform.origin.z), grown[0]
		):
			out.append(k)
	return out


func _diff_green(old: Array, now: Array) -> void:
	var old_s := _index(old, green_sig)
	var now_s := _index(now, green_sig)
	for sig: String in old_s:
		if not now_s.has(sig) and _green.has(sig):
			cells.remove_kit(_green[sig])
			_green.erase(sig)
	for sig: String in now_s:
		if not old_s.has(sig) and not _green.has(sig):
			var p := make_green(now_s[sig])
			if p != null:
				cells.add_kit(p)
				_green[sig] = p


## Pflanze direkt eintragen (Pinselstrich, ohne Zustandsvergleich).
func add_green(o: Dictionary) -> void:
	var p := make_green(o)
	if p != null:
		cells.add_kit(p)
		_green[green_sig(o)] = p


func remove_green(sig: String) -> void:
	if _green.has(sig):
		cells.remove_kit(_green[sig])
		_green.erase(sig)


## Signatur → Eintrag.
static func _index(list: Array, sig_fn: Callable) -> Dictionary:
	var out := {}
	for e: Dictionary in list:
		out[sig_fn.call(e)] = e
	return out
