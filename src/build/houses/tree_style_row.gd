class_name TreeStyleRow
extends HFlowContainer
## Versions of the chosen form below the cards of the green tool: colors, snow, bare or neon of
## a tree, the motif of a video board. The catalog shows one card per form ([ModelForms]), this
## row picks the version. Each form remembers its last choice ([member chosen]).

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


## Shows the versions of [param key]; hides for anything else. True if the card of its
## form changes with it (another version than before).
func show_for(key: String) -> bool:
	var form := ModelForms.form_of(key)
	if key != _shown:
		_shown = key
		_fill(form)
	var fresh := not form.is_empty() and str(chosen.get(form, ModelForms.first_of(form))) != key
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
	BuildDockLayout.caption(self, ModelForms.caption(form))
	for key: String in ModelForms.versions(form):
		var card := BuildDockLayout.item_card(
			ModelForms.version_label(key),
			CatalogThumbs.greenery(key),
			key == _shown,
			style_chosen.emit.bind(key)
		)
		card.custom_minimum_size = CARD
		add_child(card)
