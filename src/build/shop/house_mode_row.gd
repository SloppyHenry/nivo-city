class_name HouseModeRow
extends ToolModes
## Modes of the house tool side by side on one field, like the kinds above the cards.

const WIDE := 54.0


func _init(names: Array[String], tips: Array[String] = []) -> void:
	super(names, tips)
	add_theme_constant_override("h_separation", 0)
	for b: Button in _chips:
		b.custom_minimum_size = Vector2(WIDE, ShopUi.H)


func select(i: int) -> void:
	super(i)
	for k: int in _chips.size():
		ShopUi.flatten(_chips[k], k == mode, ShopUi.flat())
