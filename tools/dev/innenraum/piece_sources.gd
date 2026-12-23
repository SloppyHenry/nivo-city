class_name PieceSources
extends RefCounted
## Where the furniture of the houses comes from. The same name may be in several folders: the
## first one counts, in the order in which the houses were furnished with them.

const ROOT := "res://assets/models/innen/"
const FOLDERS: PackedStringArray = [
	"wohnungsmoebel",
	"moebel",
	"laden",
	"requisiten",
	"bowling",
	"kino",
	"nachtleben",
	"technik",
	"waren",
	"spielgeraete",
]
## Things held in a hand ([NightHands]), no furniture.
const HELD := "hand_"


## {name: path of the GLB}.
static func all() -> Dictionary:
	var out := {}
	for folder: String in FOLDERS:
		for file: String in DirAccess.get_files_at(ROOT + folder):
			var part := file.get_basename()
			if file.ends_with(".glb") and not part.begins_with(HELD) and not out.has(part):
				out[part] = ROOT + folder + "/" + file
	return out
