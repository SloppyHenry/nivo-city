class_name HomeAreaBar
extends HBoxContainer
## Bar of the "Tapeten, Böden & Decken" tool: how much one click covers.

## Scope, chip text, what it does.
const SCOPES: Array = [
	["teil", "Einzeln", "eine Wand, ein Boden oder eine Decke"],
	["raum", "Ganzer Raum", "bei Tapeten alle Wände des Raums"],
	["alles", "Ganze Wohnung", "überall auf einmal"],
]

var scope := "teil"
var _chips := HBoxContainer.new()
var _text: Label


func _init() -> void:
	name = "FlaechenLeiste"
	visible = false
	add_theme_constant_override("separation", 4)


func _ready() -> void:
	BuildDockLayout.caption(self, "Ein Klick")
	_chips.add_theme_constant_override("separation", 2)
	add_child(_chips)
	BuildDockLayout.vline(self)
	_text = BuildDockLayout.label(self, "", NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_render()


func choose(s: String) -> void:
	scope = s
	_render()


func _render() -> void:
	if _text == null:
		return
	for c: Node in _chips.get_children():
		c.queue_free()
	for s: Array in SCOPES:
		var id := str(s[0])
		var chip := BuildDockLayout.chip(str(s[1]), id == scope, choose.bind(id))
		chip.focus_mode = Control.FOCUS_ALL
		_chips.add_child(chip)
		if id == scope:
			_text.text = str(s[2])
