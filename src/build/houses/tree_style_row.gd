class_name TreeStyleRow
extends HFlowContainer
## Versions (colors, snow, bare, neon) of the chosen tree form below the cards of the green
## tool: the catalog shows one card per form ([BlockTrees]), this row picks the version. Each
## form remembers its last choice ([member chosen]).

signal style_chosen(key: String)

const CARD := Vector2(34.0, 30.0)

## Form -> chosen key.
var chosen := {}
var _shown := ""


func _init() -> void:
	name = "Baumversionen"
	visible = false
	add_theme_constant_override("h_separation", 3)
	add_theme_constant_override("v_separation", 2)


## Shows the versions of tree [param key]; hides for anything else. True if the card of its
## form changes with it (another version than before).
func show_for(key: String) -> bool:
	var form := BlockTrees.form_of(key)
	if key != _shown:
		_shown = key
		_fill(form)
	var fresh := not form.is_empty() and str(chosen.get(form, BlockTrees.first_of(form))) != key
	if fresh:
		chosen[form] = key
	visible = not form.is_empty()
	return fresh


func _fill(form: String) -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	if form.is_empty():
		return
	BuildDockLayout.caption(self, "Version")
	for key: String in BlockTrees.versions(form):
		var card := BuildDockLayout.item_card(
			str(BlockTrees.STYLES[BlockTrees.style_of(key)]),
			CatalogThumbs.greenery(key),
			key == _shown,
			style_chosen.emit.bind(key)
		)
		card.custom_minimum_size = CARD
		add_child(card)
