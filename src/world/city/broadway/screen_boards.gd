class_name ScreenBoards
extends RefCounted
## Video boards and tickers one hangs on house walls or puts on roofs in the map editor. A key is
## "bildschirme/<form>_<motif>", e.g. "bildschirme/quer_16x9_burger": the form has a model, the
## motif is a channel of [BroadwayScreens] or the colour of a ticker, and every form shows every
## motif. The boards stand in stacks like street furniture; the shader starts each one elsewhere
## in the programme by its place.

const GROUP := "bildschirme/"
const BAND := GROUP + "band_"
## Boards on a scaffold for roofs; all others hang on a wall ([method PropModels.wall_height]).
const ROOF := GROUP + "dach_"
const FORMS: Dictionary[String, String] = {
	"quer_6x4": "Tafel 6 × 4 m",
	"quer_10x6": "Tafel 10 × 6 m",
	"quer_16x9": "Tafel 16 × 9 m",
	"quer_24x16": "Tafel 24 × 16 m",
	"hoch_4x8": "Hochkant 4 × 8 m",
	"hoch_6x12": "Hochkant 6 × 12 m",
	"hoch_8x16": "Hochkant 8 × 16 m",
	"fahne_2x10": "Fahne 10 m",
	"band_12": "Laufband 12 m",
	"dach_10x6": "Dach 10 × 6 m",
	"dach_16x9": "Dach 16 × 9 m",
}
## Motif -> label, in display order; the first one stands for a form until another is chosen.
const MOTIFS: Dictionary[String, String] = {
	"stadt": "Nivo City",
	"nudeln": "Nudeln",
	"burger": "Burger",
	"flasche": "Getränk",
	"kino": "Kino",
	"show": "Show",
	"konzert": "Konzert",
	"parfuem": "Parfüm",
	"turnschuh": "Turnschuh",
	"auto": "Auto",
	"spiel": "Videospiel",
	"gesicht": "Gesicht",
	"planet": "Planet",
	"wellen": "Wellen",
	"kurse": "Kurse",
	"rabatt": "Rabatt",
}
const TICKERS: Dictionary[String, String] = {
	"cyan": "Cyan",
	"gelb": "Gelb",
	"rot": "Rot",
	"pink": "Pink",
	"gruen": "Grün",
	"creme": "Creme",
}

## Board -> its screen material.
static var _made: Dictionary[String, ShaderMaterial] = {}


static func is_board(key: String) -> bool:
	return key.begins_with(GROUP)


static func on_roof(key: String) -> bool:
	return key.begins_with(ROOF)


## Motifs of [param key]'s form -> label.
static func motifs(key: String) -> Dictionary[String, String]:
	return TICKERS if key.begins_with(BAND) else MOTIFS


## Motif of [param key], "" for anything but a board with one.
static func motif_of(key: String) -> String:
	var last := key.get_slice("_", key.get_slice_count("_") - 1) if is_board(key) else ""
	return last if motifs(key).has(last) else ""


## Form of [param key] ("bildschirme/quer_16x9"), "" for anything but a board.
static func form_of(key: String) -> String:
	var motif := motif_of(key)
	return "" if motif.is_empty() else key.trim_suffix("_" + motif)


## Model behind [param key]: a board is the model of its form with a motif.
static func model_of(key: String) -> String:
	var form := form_of(key)
	return key if form.is_empty() else form


static func versions(form: String) -> Array[String]:
	var out: Array[String] = []
	for motif: String in motifs(form):
		out.append("%s_%s" % [form, motif])
	return out


## Every form with every motif.
static func all_keys() -> Array[String]:
	var out: Array[String] = []
	for form: String in FORMS:
		out.append_array(versions(GROUP + form))
	return out


## Puts the programme on the screens of [param mesh], the near or far stage of [param key].
static func dress(key: String, mesh: Mesh) -> void:
	if motif_of(key).is_empty() or mesh == null:
		return
	for s: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if mat == null or not BroadwayScreens.is_animated(mat.resource_name):
			continue
		if not _made.has(key):
			var kind := mat.resource_name.get_slice("_", 0)
			_made[key] = BroadwayScreens.make(kind + "_" + motif_of(key), PanelSizes.of(mesh, s))
		mesh.surface_set_material(s, _made[key])


## The stack [param batch] around [param center] gets the clips of [param city], a
## [CityBuildings] (not named as a type, so that tools without the autoloads can load this).
static func announce(city: Node3D, batch: String, center: Vector3) -> void:
	var key := batch.get_slice("@", 0)
	var clips: Node = null
	if is_board(key):
		clips = city.get(&"clips") as Node
	if clips != null:
		clips.call(&"put", batch, materials(key), center)


## The screen material of [param key] for [BroadwayClips].
static func materials(key: String) -> Array[ShaderMaterial]:
	if not _made.has(key):
		dress(key, BuildingAssets.far_mesh(key))
	var out: Array[ShaderMaterial] = []
	if _made.has(key):
		out.append(_made[key])
	return out
