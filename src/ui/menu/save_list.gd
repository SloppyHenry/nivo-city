class_name SaveList
extends MenuScreen
## Liste der Spielstände zum Laden oder Speichern (Hauptmenü und Pausemenü).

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


## Liste neu aufbauen und den ersten brauchbaren Eintrag fokussieren.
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
	# Laden geht nur mit gültigem Stand; Speichern auch auf leere oder beschädigte Plätze,
	# aber nicht auf den Autosave.
	card.disabled = (not ok) if not saving else (slot == SaveGame.AUTO)


static func _describe(d: Dictionary) -> String:
	var karte: Dictionary = d["karte"]
	var when := str(d["datum"]).replace("T", " ").left(16)
	var seconds := float(d["uhr"]["sekunden"])
	return (
		"%s · %s · %s · %s"
		% [
			str(karte["name"]),
			SaveGame.clock_text(SaveGame.clock_hours(seconds)),
			SaveGame.duration_text(seconds),
			when,
		]
	)
