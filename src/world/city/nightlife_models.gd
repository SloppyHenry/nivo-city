class_name NightlifeModels
extends RefCounted
## Pubs, bars and clubs with a terrace. They are placed by hand on the map (or in the
## building editor) and never drawn by [BlockBuildingPlanner]: a terrace needs room in front
## of the house and a corner pub needs a real corner. Pure data.

const GROUP := "nachtleben"
## City area -> models that suit it; the building editor shows them under these tabs.
const AREAS: Dictionary = {
	"ALTSTADT":
	[
		"nachtleben/kneipe_altstadt",
		"nachtleben/kneipe_ecke",
		"nachtleben/brauhaus",
		"nachtleben/irish_pub",
	],
	"KULTURMEILE": ["nachtleben/irish_pub", "nachtleben/livemusik", "nachtleben/rooftop_bar"],
	"BAHNHOFSVIERTEL":
	[
		"nachtleben/billardkneipe",
		"nachtleben/grossraumdisco",
		"nachtleben/shisha_lounge",
	],
	"INDUSTRIE": ["nachtleben/techno_club", "nachtleben/billardkneipe"],
	"UFER": ["nachtleben/strandbar"],
}
## Up to here (m) the near stage shows: the mid stage has no terrace furniture, and guests
## sit there ([NightLife]).
const NEAR_M := 58.0
## Depth of the terrace in front of the entrance facade (m); it belongs to the lot and must
## not lie on the sidewalk.
const TERRACE_M: Dictionary = {
	"nachtleben/billardkneipe": 2.0,
	"nachtleben/brauhaus": 10.0,
	"nachtleben/grossraumdisco": 6.0,
	"nachtleben/irish_pub": 2.5,
	"nachtleben/kneipe_altstadt": 2.0,
	"nachtleben/kneipe_ecke": 2.5,
	"nachtleben/livemusik": 3.0,
	"nachtleben/rooftop_bar": 2.0,
	"nachtleben/shisha_lounge": 2.5,
	"nachtleben/strandbar": 11.0,
	"nachtleben/techno_club": 6.0,
}


## All models, sorted.
static func all() -> Array[String]:
	var out: Array[String] = []
	out.assign(TERRACE_M.keys())
	out.sort()
	return out


## The lot of [param key] in local xz: the house plus its terrace (front = −Z).
static func lot(key: String) -> Rect2:
	var body := BuildingAssets.rect(key)
	var deep := float(TERRACE_M.get(key, 0.0))
	return Rect2(body.position - Vector2(0.0, deep), body.size + Vector2(0.0, deep))
