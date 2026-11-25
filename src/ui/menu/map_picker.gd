class_name MapPicker
extends MenuScreen
## Kartenauswahl für „Neues Spiel“: Neontal, eigene Karten aus `user://karten/`
## und „Neue Karte bauen“.

## [param dir] ist der Kartenordner ("" = Neontal); [param id] "" bei Neontal.
signal map_chosen(dir: String)
signal build_new

const NEONTAL_PREVIEW := "res://resources/karten/neontal/vorschau.png"


func _init() -> void:
	super._init("NEUES SPIEL", "Karte wählen · Esc zurück")
	name = "MapPicker"
	limit_height(190.0)


func _ready() -> void:
	_fill()
	focus_first()


func _fill() -> void:
	add_card(
		"Neontal",
		"Mitgelieferte Stadt mit Hügeln, Verkehr, Bürger:innen",
		NEONTAL_PREVIEW,
		map_chosen.emit.bind("")
	)
	for e: Dictionary in MapLibrary.list():
		_add_user(e)
	add_card("+ Neue Karte bauen", "Im Bau-Modus anlegen, dann spielen", "", build_new.emit)


func _add_user(e: Dictionary) -> void:
	var id := str(e["id"])
	if not bool(e.get("ok", false)):
		var bad := add_card(str(e["name"]), "beschädigt – nicht spielbar", "", func() -> void: pass)
		bad.disabled = true
		return
	var dir := MapLibrary.user_dir(id)
	var when := Time.get_datetime_string_from_unix_time(int(e["modified"]), true)
	add_card(
		str(e["name"]),
		"Eigene Karte · %s" % when,
		dir.path_join(MapLibrary.PREVIEW),
		map_chosen.emit.bind(dir)
	)
