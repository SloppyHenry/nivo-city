class_name ShopMotifs
extends RefCounted
## Pictures for the signs of a shop: which ones fit a side, and their part of the atlas.

const FRONT := "vorne"
const SIDE := "seitlich"
## Start of the names that fit a side.
const PREFIX: Dictionary[String, String] = {FRONT: "quer_", SIDE: "hoch_"}
## Pictures that suit any shop.
const GENERAL: Dictionary[String, Array] = {
	FRONT: ["quer_offen2", "quer_nachbarn", "quer_katze_fische"],
	SIDE: ["hoch_hier_rein", "hoch_laternen", "hoch_katzen"],
}


## All pictures for [param side].
static func all(side: String) -> Array[String]:
	var out: Array[String] = []
	for m: Dictionary in CityNeon._motifs():
		if str(m["name"]).begins_with(PREFIX[side]):
			out.append(str(m["name"]))
	return out


## A few pictures to choose from at once: the shown one, the one of the business, general ones.
static func near(side: String, shown: String, business: String, most: int) -> Array[String]:
	var known := all(side)
	var own := str((HouseKind.businesses().get(business, {}) as Dictionary).get(side, ""))
	var out: Array[String] = []
	for m: String in [shown, own] + GENERAL[side] + known:
		if known.has(m) and not out.has(m) and out.size() < most:
			out.append(m)
	return out


static func picture(motif: String) -> AtlasTexture:
	for m: Dictionary in CityNeon._motifs():
		if m["name"] == motif:
			var r: Array = m["rect"]
			var out := AtlasTexture.new()
			out.atlas = load(CityNeon.ATLAS)
			out.region = Rect2(r[0], r[1], r[2], r[3])
			return out
	return null


static func view(motif: String, size: Vector2) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = picture(motif)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = size
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic


## Picture tiles, [param on] lit; [param cb] gets the name.
static func tiles(parent: Control, names: Array[String], on: String, cb: Callable) -> void:
	for motif: String in names:
		var quiet := ShopUi.flat(0.06)
		var b := ShopUi.button("", motif == on, cb.bind(motif), quiet)
		b.name = motif
		b.custom_minimum_size = Vector2(ShopUi.TILE, ShopUi.TILE)
		parent.add_child(b)
		var pic := view(motif, Vector2.ZERO)
		b.add_child(pic)
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
