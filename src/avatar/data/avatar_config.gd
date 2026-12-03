class_name AvatarConfig
extends Resource
## Avatar-Konfiguration: welche Teile, welche Farben. Farben sind Indizes in NeonPalette-Listen,
## damit das Spiel sie 1:1 übernehmen kann. Speicherformat: JSON (siehe [method to_dict]).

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
## Rolle → Farbindex (siehe AvatarColors.LISTS).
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
## Seed, aus dem der Avatar erzeugt wurde (-1 = von Hand gebaut).
@export var seed_value: int = -1


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"teile": parts.duplicate(),
		"accessoires": accessories.duplicate(),
		"farben": colors.duplicate(),
		"ausdruck": expression,
		# Auf Hundertstel, so wie sie aus JSON zurückkommt (sonst 0.9500000000000001 ≠ 0.95).
		"groesse": roundf(height * 100.0) / 100.0,
		"seed": seed_value,
	}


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
	return c
