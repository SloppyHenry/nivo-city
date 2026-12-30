class_name SpeedoStyles
extends RefCounted
## The speed display styles the player can pick: ids as saved, names and drawings.

const DEFAULT := "ring"
const IDS: Array[String] = ["ring", "rings", "flat", "sport", "plain", "oldtimer", "retro", "pixel"]
const NAMES := {
	"de":
	[
		"Neonring",
		"Zwei Ringe",
		"Flach",
		"Sportlich",
		"Sachlich",
		"Oldtimer",
		"Retro-Digital",
		"Pixel"
	],
	"en":
	["Neon ring", "Two rings", "Flat", "Sporty", "Plain", "Vintage", "Retro digital", "Pixel"],
}


static func names(locale: String) -> PackedStringArray:
	return PackedStringArray(NAMES["en" if locale.to_lower().begins_with("en") else "de"])


static func make(id: String) -> SpeedoFace:
	var style := id if IDS.has(id) else DEFAULT
	var script: GDScript = load("res://src/ui/hud/speedo/face_%s.gd" % style)
	return script.new() as SpeedoFace
