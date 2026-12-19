@tool
class_name AvatarConfig
extends Resource
## Avatar configuration: which parts, which colors. Colors are indices into NeonPalette lists
## so the game can take them over 1:1. Storage format: JSON (see [method to_dict]).

const VERSION := 1

@export var parts: Dictionary = {
	"kopf": "crt",
	"frisur": "glatze",
	"kopfbedeckung": "keine",
	"oberteil": "tshirt",
	"jacke": "keine",
	"hose": "hose",
	"schuhe": "sneaker",
}
@export var accessories: Array[String] = []
## Role → color index (see AvatarColors.LISTS).
@export var colors: Dictionary = {
	"haut": 1,
	"haar": 1,
	"oberteil": 2,
	"unterteil": 0,
	"jacke": 8,
	"schuhe": 3,
	"kopfbedeckung": 4,
	"gehaeuse": 0,
	"neon": 1,
	"gesicht": 1,
}
@export var expression: String = "froh"
@export_range(0.85, 1.15) var height: float = 1.0
## Seed the avatar was generated from (-1 = built by hand).
@export var seed_value: int = -1
## Optional NivopixelV2 (3D-Figuren) outfit ID ("" = derived automatically from Voxel clothing).
@export var v2_outfit: String = ""
## Optional NivopixelV2 body form key from stil_mapping.json ("" = default proportions).
@export var v2_form: String = ""


func to_dict() -> Dictionary:
	var out: Dictionary = {
		"version": VERSION,
		"teile": parts.duplicate(),
		"accessoires": accessories.duplicate(),
		"farben": colors.duplicate(),
		"ausdruck": expression,
		# Rounded to hundredths, the way it comes back from JSON (otherwise 0.9500000000000001 ≠ 0.95).
		"groesse": roundf(height * 100.0) / 100.0,
		"seed": seed_value,
	}
	if not v2_outfit.is_empty():
		out["outfit"] = v2_outfit
	if not v2_form.is_empty():
		out["form"] = v2_form
	return out


static func from_dict(d: Dictionary) -> AvatarConfig:
	var c := AvatarConfig.new()
	var teile: Dictionary = d.get("teile", {}) as Dictionary
	if teile.has("haare"):
		var old_id: String = str(teile["haare"])
		var idx: int = old_id.rfind("_")
		if idx >= 0:
			c.parts["frisur"] = old_id.substr(0, idx)
			c.parts["kopfbedeckung"] = old_id.substr(idx + 1)
		else:
			c.parts["frisur"] = old_id
			c.parts["kopfbedeckung"] = "keine"
	for k: String in teile:
		if k == "haare":
			continue
		if c.parts.has(k):
			c.parts[k] = str(teile[k])
	if not c.parts.has("frisur"):
		c.parts["frisur"] = "glatze"
	if not c.parts.has("kopfbedeckung"):
		c.parts["kopfbedeckung"] = "keine"
	c.accessories.assign(
		(d.get("accessoires", []) as Array).map(func(a: Variant) -> String: return str(a))
	)
	for k: String in d.get("farben", {}) as Dictionary:
		c.colors[k] = int(d["farben"][k])
	c.expression = str(d.get("ausdruck", c.expression))
	c.height = float(d.get("groesse", 1.0))
	c.seed_value = int(d.get("seed", -1))
	c.v2_outfit = str(d.get("outfit", ""))
	c.v2_form = str(d.get("form", ""))
	return c
