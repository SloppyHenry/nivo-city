class_name MapPicker
extends MenuScreen
## Map selection for "New game": Neontal, own maps from `user://karten/`
## and "Build new map".

## [param dir] is the map folder ("" = Neontal); [param id] "" for Neontal.
signal map_chosen(dir: String)
signal build_new

## false hides "Build new map" (hosting).
var allow_new: bool = true

const NEONTAL_PREVIEW := "res://resources/karten/neontal/vorschau.png"


func _init() -> void:
	super._init("NEUES SPIEL", "Karte wählen · Esc zurück", "A Karte wählen · B zurück")
	name = "MapPicker"
	limit_height(190.0)


func _ready() -> void:
	_fill()
	focus_first()


func _fill() -> void:
	var neontal := MapStore.load_map(MapSource.NEONTAL_DIR)
	var base := _info_text(MapLibrary.info_for(neontal), false) if neontal != null else ""
	add_card(
		"Nivo  ·  mitgeliefert",
		"Hügel, Verkehr, Bürger:innen",
		NEONTAL_PREVIEW,
		map_chosen.emit.bind(""),
		base
	)
	for e: Dictionary in MapLibrary.list():
		_add_user(e)
	if allow_new:
		add_card("+ Neue Karte bauen", "Im Bau-Modus anlegen, dann spielen", "", build_new.emit)


func _info_text(info: Dictionary, with_houses: bool = true) -> String:
	var size: Vector2 = info["size"]
	if not with_houses:  # Neontal: generator houses don't count here
		return (
			"%.1f × %.1f km · %d Straßen" % [size.x / 1000.0, size.y / 1000.0, int(info["streets"])]
		)
	return (
		"%.1f × %.1f km · %d Straßen · %d Häuser"
		% [size.x / 1000.0, size.y / 1000.0, int(info["streets"]), int(info["houses"])]
	)


func _add_user(e: Dictionary) -> void:
	var id := str(e["id"])
	if id.begins_with("_"):
		return  # interne Ordner (Autosaves, Testkarten)
	if not bool(e.get("ok", false)):
		var bad := add_card(
			MapSource.display_name(str(e["name"])),
			"beschädigt – nicht spielbar",
			"",
			func() -> void: pass
		)
		bad.disabled = true
		return
	var dir := MapLibrary.user_dir(id)
	var when := Time.get_datetime_string_from_unix_time(int(e["modified"]), true).left(10)
	add_card(
		MapSource.display_name(str(e["name"])),
		"Eigene Karte · geändert %s" % when,
		dir.path_join(MapLibrary.PREVIEW),
		map_chosen.emit.bind(dir),
		_info_text(e["info"])
	)
