class_name PadCursor
extends Control
## B6-D: kleines Fadenkreuz aus der NeonPalette. Es erscheint nur, wenn der
## rechte Stick den virtuellen Cursor bewegt hat; Mausbewegung blendet es aus.

const ARM := 7.0
const GAP := 2.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	custom_minimum_size = Vector2((ARM + GAP) * 2.0, (ARM + GAP) * 2.0)


func _draw() -> void:
	var c := NeonPalette.NEON_CYAN
	var r := float(ARM + GAP)
	draw_line(Vector2(-r, 0.0), Vector2(-GAP, 0.0), c)
	draw_line(Vector2(GAP, 0.0), Vector2(r, 0.0), c)
	draw_line(Vector2(0.0, -r), Vector2(0.0, -GAP), c)
	draw_line(Vector2(0.0, GAP), Vector2(0.0, r), c)
