class_name RemotePlayers
extends Node3D
## Zeigt die Mitspieler aus der Nachricht `mitspieler` in der Welt.

## So weit hinkt die Anzeige hinterher, damit zwischen Meldungen interpoliert werden kann.
const DELAY := 0.15

var _figures: Dictionary[String, RemotePlayer] = {}


## Übernimmt die Liste: Einträge {id, name, x, z, yaw, modus}. Fehlende verschwinden.
func show_players(list: Array) -> void:
	var now := _now()
	var seen: Dictionary[String, bool] = {}
	for raw: Variant in list:
		var entry := clean(raw)
		if entry.is_empty():
			continue
		var id: String = entry["id"]
		seen[id] = true
		if not _figures.has(id):
			var figure := RemotePlayer.new()
			figure.setup(id, entry["name"])
			_figures[id] = figure
			add_child(figure)
		_figures[id].mode = entry["mode"]
		_figures[id].buffer.add(now, entry["pos"], entry["yaw"])
	for id: String in _figures.keys():
		if not seen.has(id):
			_figures[id].queue_free()
			_figures.erase(id)


## Die Figur zu [param player_id]; null, wenn sie nicht zu sehen ist.
func figure(player_id: String) -> RemotePlayer:
	return _figures.get(player_id)


func count() -> int:
	return _figures.size()


## Geprüfter Eintrag {id, name, pos, yaw, mode}; {} wenn er unbrauchbar ist.
static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	if not d.get("id") is String or not d.get("name") is String:
		return {}
	var spot := ServerSections.spot(d)
	if spot.is_empty() or str(d["id"]).is_empty():
		return {}
	return {
		"id": str(d["id"]).left(ServerCore.MAX_ID_LENGTH),
		"name": str(d["name"]).left(PlayerName.MAX_LENGTH),
		"pos": Vector2(spot["x"], spot["z"]),
		"yaw": spot["yaw"],
		"mode": spot["modus"],
	}


func _process(delta: float) -> void:
	var time := _now() - DELAY
	var road := _road()
	for figure_node: RemotePlayer in _figures.values():
		figure_node.advance(time, delta, road)


## Die Fahrbahn der Stadt neben diesem Node; null ohne Stadt (alles flach).
func _road() -> RoadHeight:
	var parent := get_parent()
	var life := null if parent == null else parent.get_node_or_null("CityLife") as CityLife
	return null if life == null else life.road


static func _now() -> float:
	return Time.get_ticks_usec() / 1.0e6
