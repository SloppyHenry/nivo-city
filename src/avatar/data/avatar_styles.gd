class_name AvatarStyles
extends RefCounted
## Style catalog from Blender (`assets/models/menschen/kleiderkatalog.json`): style → parts per
## slot and three color variants (hex). Colors are mapped to the nearest NeonPalette color.

const FILE := "res://assets/models/menschen/kleiderkatalog.json"
## Blender slot → avatar slot and color role.
const SLOTS: Dictionary = {
	"oberteil": ["oberteil", "oberteil"],
	"jacke": ["jacke", "jacke"],
	"unterteil": ["hose", "unterteil"],
	"schuhe": ["schuhe", "schuhe"],
	"kopfbedeckung": ["kopfbedeckung", "kopfbedeckung"],
}

static var _styles: Dictionary = {}


## All styles that work without work clothes (at most one work part, which is dropped).
static func names() -> Array[String]:
	var out: Array[String] = []
	for n: String in _load():
		if _work_parts(_load()[n]) <= 1:
			out.append(n)
	out.sort()
	return out


## Applies style [param style] with color variant [param variant] to [param c]; work parts
## stay as they are (randomness never picks work clothes).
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


## Index of the nearest clothing color in NeonPalette.CLOTHING.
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
