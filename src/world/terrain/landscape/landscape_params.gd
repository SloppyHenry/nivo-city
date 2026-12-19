class_name LandscapeParams
extends RefCounted
## Settings of the landscape generator: template (from the concept) and sliders. The
## templates are only starting values of the sliders; [method pack] gives the floats the
## Rust generator (`LandscapeNative`) reads, in its fixed order.

const TEMPLATES: Array[String] = [
	"Flach mit Kanal", "Flusstal", "Küstenstadt", "Hügelstadt", "Bergkessel"
]
const HILL_TOWN := 3
## Slider: key, title, min, max, step.
const SLIDERS: Array = [
	["relief", "Relief", 0.0, 1.5, 0.1],
	["rauheit", "Rauheit", 0.0, 1.0, 0.1],
	["huegel", "Hügel", 0.0, 1.5, 0.1],
	["taeler", "Täler", 0.0, 1.5, 0.1],
	["fluss", "Flüsse", 0.0, 1.5, 0.1],
	["meer", "Meer", 0.0, 1.0, 0.1],
	["stadt", "Stadtfläche", 0.0, 1500.0, 100.0],
	["terrassen", "Terrassen", 0.0, 1.0, 0.1],
	["erosion", "Erosion", 0.0, 1.5, 0.1],
]
## Slider values per template (same order as [constant TEMPLATES]).
const PRESETS: Array[Dictionary] = [
	{
		"relief": 0.1,
		"rauheit": 0.2,
		"huegel": 0.2,
		"taeler": 0.1,
		"fluss": 0.3,
		"meer": 0.0,
		"stadt": 700.0,
		"terrassen": 0.0,
		"erosion": 0.3
	},
	{
		"relief": 1.0,
		"rauheit": 0.5,
		"huegel": 0.5,
		"taeler": 0.3,
		"fluss": 1.0,
		"meer": 0.0,
		"stadt": 500.0,
		"terrassen": 0.0,
		"erosion": 1.0
	},
	{
		"relief": 0.8,
		"rauheit": 0.4,
		"huegel": 0.5,
		"taeler": 0.4,
		"fluss": 0.7,
		"meer": 0.6,
		"stadt": 500.0,
		"terrassen": 0.3,
		"erosion": 0.8
	},
	{
		"relief": 0.4,
		"rauheit": 0.5,
		"huegel": 1.0,
		"taeler": 0.5,
		"fluss": 0.5,
		"meer": 0.0,
		"stadt": 400.0,
		"terrassen": 0.6,
		"erosion": 0.6
	},
	{
		"relief": 1.2,
		"rauheit": 0.6,
		"huegel": 0.4,
		"taeler": 0.3,
		"fluss": 0.8,
		"meer": 0.0,
		"stadt": 450.0,
		"terrassen": 0.4,
		"erosion": 1.1
	},
]


## Values of [param template] with [param seed] ("vorlage", "seed" and every slider key).
static func preset(template: int, seed: int) -> Dictionary:
	var t := clampi(template, 0, TEMPLATES.size() - 1)
	var d := PRESETS[t].duplicate()
	d["vorlage"] = t
	d["seed"] = seed
	return d


## Complete settings from [param d]; the old generator keys (seed, huegel, berge, taeler)
## become a hill town with those values.
static func complete(d: Dictionary) -> Dictionary:
	var out := preset(int(d.get("vorlage", HILL_TOWN)), int(d.get("seed", 1)))
	if d.has("berge") and not d.has("relief"):
		out["relief"] = float(d["berge"])
	for s: Array in SLIDERS:
		if d.has(s[0]):
			out[s[0]] = clampf(float(d[s[0]]), float(s[2]), float(s[3]))
	return out


## Floats for `LandscapeNative` (order of `params.rs`); [param center] = town core center.
static func pack(d: Dictionary, center: Vector2) -> PackedFloat32Array:
	var c := complete(d)
	return PackedFloat32Array(
		[
			float(c["seed"]),
			float(c["vorlage"]),
			c["relief"],
			c["rauheit"],
			c["huegel"],
			c["taeler"],
			c["fluss"],
			c["meer"],
			c["stadt"],
			c["terrassen"],
			c["erosion"],
			center.x,
			center.y,
		]
	)
