class_name HomeMood
extends RefCounted
## Mood of a home as the Rust rules store it (`einrichtung_licht.rs`): the colour names of
## lamps and neon signs, and the neon sign's text on its piece.

const COLORS := {
	"warm": NeonPalette.LAMP_WARM,
	"kalt": NeonPalette.LAMP_COOL,
	"pink": NeonPalette.NEON_PINK,
	"cyan": NeonPalette.NEON_CYAN,
	"violett": NeonPalette.NEON_VIOLET,
	"gruen": NeonPalette.NEON_GREEN,
	"gelb": NeonPalette.NEON_YELLOW,
}
const NAMES := ["warm", "kalt", "pink", "cyan", "violett", "gruen", "gelb"]
const SIGN := "NeonText"
const BRIGHT_MIN := 10
const BRIGHT_MAX := 100


static func color_of(name: String) -> Color:
	return COLORS.get(name, NeonPalette.LAMP_WARM)


## The colour name after [param name] in the cycle.
static func next_color(name: String) -> String:
	return NAMES[(NAMES.find(name) + 1) % NAMES.size()]


## Lamp light of piece [param uid] in room [param state]: `{farbe, hell}`.
static func light_of(state: Dictionary, uid: String) -> Dictionary:
	return (state.get("licht", {}) as Dictionary).get(uid, {"farbe": "warm", "hell": 70})


## Shows the sign text of [param state] on neon sign piece [param node].
static func show_sign(node: Node3D, state: Dictionary, uid: String) -> void:
	var entry: Dictionary = (state.get("schilder", {}) as Dictionary).get(uid, {})
	var label := node.get_node_or_null(SIGN) as Label3D
	if entry.is_empty():
		if label != null:
			label.visible = false
		return
	if label == null:
		label = Label3D.new()
		label.name = SIGN
		label.pixel_size = 0.004
		label.font_size = 64
		label.outline_size = 0
		label.shaded = false
		label.double_sided = true
		label.position = Vector3(0.0, 0.6, 0.06)
		node.add_child(label)
	var color := color_of(str(entry["farbe"]))
	label.text = str(entry["text"])
	label.modulate = color
	label.visible = true
