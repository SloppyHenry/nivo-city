class_name AvatarStyles
extends RefCounted
## Stilkatalog aus Blender (B67, `assets/models/menschen/kleiderkatalog.json`): Stil → Teile je
## Slot und drei Farbvarianten (Hex). Farben werden auf die nächste NeonPalette-Farbe abgebildet.

const FILE := "res://assets/models/menschen/kleiderkatalog.json"
## Blender-Slot → Avatar-Slot und Farbrolle.
const SLOTS: Dictionary = {
	"oberteil": ["oberteil", "oberteil"],
	"jacke": ["jacke", "jacke"],
	"unterteil": ["hose", "unterteil"],
	"schuhe": ["schuhe", "schuhe"],
	"kopfbedeckung": ["kopfbedeckung", "kopfbedeckung"],
}

static var _styles: Dictionary = {}


## Alle Stile, die ohne Berufskleidung auskommen (höchstens ein Berufsteil, das wegfällt).
static func names() -> Array[String]:
	var out: Array[String] = []
	for n: String in _load():
		if _work_parts(_load()[n]) <= 1:
			out.append(n)
	out.sort()
	return out


## Wendet Stil [param style] mit Farbvariante [param variant] auf [param c] an; Berufsteile
## bleiben, wie sie sind (der Zufall nimmt keine Berufskleidung).
static func apply(c: AvatarConfig, style: String, variant: int) -> void:
	var s: Dictionary = _load().get(style, {})
	if s.is_empty():
		return
	var colors: Array = s.get("farbvarianten", [])
	var hexes: Dictionary = colors[posmod(variant, colors.size())] if not colors.is_empty() else {}
	for slot: String in SLOTS:
		var target: String = SLOTS[slot][0]
		var id: String = str(s.get(slot, ""))
		if id != "" and not AvatarCatalog.is_work(target, id):
			c.parts[target] = id
		if hexes.has(slot):
			c.colors[SLOTS[slot][1]] = nearest(Color(str(hexes[slot])))


## Index der nächsten Kleidungsfarbe in NeonPalette.CLOTHING.
static func nearest(col: Color) -> int:
	var best := 0
	var best_d := INF
	for i: int in NeonPalette.CLOTHING.size():
		var p: Color = NeonPalette.CLOTHING[i]
		var d: float = (
			pow(p.r - col.r, 2.0) * 0.3
			+ pow(p.g - col.g, 2.0) * 0.59
			+ pow(p.b - col.b, 2.0) * 0.11
		)
		if d < best_d:
			best_d = d
			best = i
	return best


static func _work_parts(s: Dictionary) -> int:
	var n := 0
	for slot: String in SLOTS:
		if AvatarCatalog.is_work(SLOTS[slot][0], str(s.get(slot, ""))):
			n += 1
	return n


static func _load() -> Dictionary:
	if _styles.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if data is Dictionary:
			_styles = (data as Dictionary).get("stile", {})
	return _styles
