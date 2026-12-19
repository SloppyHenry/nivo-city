class_name HomeWallBar
extends HBoxContainer
## Bar of the "Wände" tool in the context bar: kind chips (hoch, halb, abreißen) and the
## price per metre. Lies in the slot of [BuildContextBar]; hidden for every other tool.

signal kind_chosen(kind: String)

## Kind, chip text, price text.
const KINDS: Array = [
	["voll", "Hohe Wand", "25 CR/m"],
	["halb", "Halbhohe Wand", "15 CR/m"],
	["abriss", "Abreißen", "10 CR je Stück · eigene Wände geben 70 % zurück"],
]

var kind := "voll"
var _chips := HBoxContainer.new()
var _price: Label


func _init() -> void:
	name = "WandLeiste"
	visible = false
	add_theme_constant_override("separation", 4)


func _ready() -> void:
	BuildDockLayout.caption(self, "Art")
	_chips.add_theme_constant_override("separation", 2)
	add_child(_chips)
	BuildDockLayout.vline(self)
	_price = BuildDockLayout.label(self, "", NeonMenuStyle.SIZE_SMALL, NeonPalette.SIGNAL_YELLOW)
	_price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_render()


func choose(k: String) -> void:
	kind = k
	_render()
	kind_chosen.emit(k)


func _render() -> void:
	if _price == null:
		return
	for c: Node in _chips.get_children():
		c.queue_free()
	for k: Array in KINDS:
		var id := str(k[0])
		var chip := BuildDockLayout.chip(str(k[1]), id == kind, choose.bind(id))
		chip.focus_mode = Control.FOCUS_ALL
		_chips.add_child(chip)
		if id == kind:
			_price.text = str(k[2])
