class_name PixelIcon
extends Control
## Crisp pixel-art bitmap icons ported from neonpixel-hud.py, rendered with NeonPalette colors.

const PATTERNS: Dictionary = {
	&"skyline": ["0001000", "0101000", "0101100", "1101101", "1111111", "1111111"],
	&"hammer": ["0111100", "1111110", "0011000", "0011000", "0011000", "0011000"],
	&"house": ["0001000", "0011100", "0111110", "1111111", "0110110", "0110110"],
	&"district": ["001100", "011110", "110011", "110011", "011110", "001100"],
	&"street": ["10101", "10001", "10101", "10001", "10101"],
	&"green": ["00100", "01110", "11111", "01110", "00100"],
	&"terrain": ["0000000", "0010000", "0111010", "1111111", "1111111"],
	&"water": ["0110011", "1001100", "0000000", "0110011", "1001100"],
	&"demolish": ["01110", "11111", "01010", "01010", "01110"],
	&"select": ["10000", "11000", "11100", "11110", "10100", "00010"],
	&"start": ["11110", "11111", "11110", "10000", "10000"],
	&"check": ["00001", "00011", "10110", "11100", "01000"],
	&"map": ["11111", "00000", "11111", "00000", "11111"],
	&"gear": ["01010", "11111", "01010", "11111", "01010"],
	&"chart": ["00001", "00101", "10101", "10101", "11111"],
	&"preview": ["01110", "10001", "10101", "10001", "01110"],
	&"play": ["1000", "1100", "1110", "1100", "1000"],
	&"help": ["01110", "10001", "00110", "00000", "00100"],
	&"undo": ["00100", "01111", "11001", "01001", "00001"],
	&"redo": ["00100", "11110", "10011", "10010", "10000"],
	&"save": ["11110", "10101", "11111", "10001", "11111"],
	&"grid": ["01010", "11111", "01010", "11111", "01010"],
	&"areas": ["00100", "01010", "10001", "01010", "00100"],
	&"plan": ["10101", "11111", "10101", "11111", "10101"],
}

var icon_id: StringName = &"house"
var tint: Color = NeonPalette.NEON_CYAN


func _init(
	id: StringName = &"house", col: Color = NeonPalette.NEON_CYAN, side: float = 10.0
) -> void:
	icon_id = id
	tint = col
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_icon(id: StringName, col: Color) -> void:
	icon_id = id
	tint = col
	queue_redraw()


func _draw() -> void:
	var rows: Array = PATTERNS.get(icon_id, PATTERNS[&"house"])
	if rows.is_empty():
		return
	var h := rows.size()
	var w := (rows[0] as String).length()
	var pad := 3.0 if minf(size.x, size.y) >= 12.0 else 0.0
	var avail_w := maxf(1.0, size.x - pad * 2.0)
	var avail_h := maxf(1.0, size.y - pad * 2.0)
	var px := floorf(minf(avail_w / float(w), avail_h / float(h)))
	px = maxf(1.0, px)
	var ox := floorf((size.x - float(w) * px) * 0.5)
	var oy := floorf((size.y - float(h) * px) * 0.5)
	for r: int in h:
		var line: String = rows[r]
		for c: int in w:
			if line[c] != "0":
				draw_rect(Rect2(ox + float(c) * px, oy + float(r) * px, px, px), tint)
