class_name SaveList
extends MenuScreen
## List of save games for loading or saving (main menu and pause menu).

signal slot_picked(slot: String)

var saving: bool = false


func _init(for_saving: bool = false) -> void:
	var title_text := "SPEICHERN" if for_saving else "SPIEL LADEN"
	super._init(title_text, "Platz wählen · Esc zurück", "A Platz wählen · B zurück")
	name = "SaveList"
	saving = for_saving
	limit_height(190.0)


func _ready() -> void:
	refresh()


## Rebuilds the list and focuses the first usable entry.
func refresh() -> void:
	clear_list()
	for e: Dictionary in SaveGame.list():
		_add(e)
	call_deferred(&"focus_first")


func _add(e: Dictionary) -> void:
	var slot := str(e["slot"])
	var empty := bool(e["leer"])
	var ok := bool(e["ok"])
	var title := str(e["label"])
	var sub := "leer"
	var image := ""
	if not empty and not ok:
		sub = "beschädigt"
	elif ok:
		var d: Dictionary = e["daten"]
		sub = _describe(d)
		image = str(e["vorschau"])
	var card := add_card(title, sub, image, slot_picked.emit.bind(slot))
	# Loading only works with a valid save; saving also works on empty or damaged slots,
	# but not on the autosave.
	card.disabled = (not ok) if not saving else (slot == SaveGame.AUTO)


static func _describe(d: Dictionary) -> String:
	var karte: Dictionary = d["karte"]
	var when := str(d["datum"]).replace("T", " ").left(16)
	var seconds := float(d["uhr"]["sekunden"])
	var rule: Dictionary = d["uhr"].get("tag", {})
	return (
		"%s · %s · %s · %s"
		% [
			MapSource.display_name(str(karte["name"])),
			SaveGame.clock_text(SaveGame.clock_hours(seconds, rule)),
			SaveGame.duration_text(seconds),
			when,
		]
	)
