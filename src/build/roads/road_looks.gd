class_name RoadLooks
extends RefCounted
## Street materials for maps that start without streets of a kind: the build mode takes
## them from the loaded city ([RoadStore]), so a new map had none and showed plain white
## roads. Same looks as [StreetBuilder]; tunnels and bridges have [TunnelLooks].

const FLAT: Dictionary = {
	"MarkierungWeiss": NeonPalette.MARKING_WHITE,
	"MarkierungGelb": NeonPalette.MARKING_YELLOW,
	"Mittelstreifen": NeonPalette.GRASS,
	"Parkweg": NeonPalette.PATH_PARK,
	"Treppe": NeonPalette.STAIRS,
	"Gleis_bed": NeonPalette.TRACK_BED,
	"Gleis_sleeper": NeonPalette.TRACK_SLEEPER,
	"Gleis_rail": NeonPalette.TRACK_RAIL,
}
const GLOW: Dictionary = {
	"ParkwegLicht": NeonPalette.PATH_GLOW_PARK,
	"SchotterwegLicht": NeonPalette.PATH_GLOW_GRAVEL,
	"WaldwegLicht": NeonPalette.PATH_GLOW_FOREST,
	"TreppeLicht": NeonPalette.STAIRS_GLOW,
	"GleisLicht": NeonPalette.TRACK_GLOW,
}


## Adds the missing street materials to [param have] (label → material).
static func fill(have: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = StreetBuilder.SEED
	if not have.has("Asphalt"):
		have["Asphalt"] = RoadTextures.wet_asphalt(rng)
	if not have.has(StreetCovers.LABEL):
		have[StreetCovers.LABEL] = StreetCovers.material()
	if not have.has("Gehweg"):
		have["Gehweg"] = RoadTextures.wet_slabs()
	if not have.has("Pflaster"):
		have["Pflaster"] = have["Gehweg"]
	if not have.has("Kantstein"):
		have["Kantstein"] = RoadTextures.wet_curb()
	if not have.has("Schotterweg"):
		have["Schotterweg"] = PathTextures.gravel()
	if not have.has("Waldweg"):
		have["Waldweg"] = PathTextures.forest()
	for label: String in FLAT:
		if not have.has(label):
			have[label] = _flat(FLAT[label])
	for label: String in GLOW:
		if not have.has(label):
			have[label] = _glow(GLOW[label])


static func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = RoadTextures.ROUGHNESS
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	SnowLayer.put_on(mat)
	return mat


static func _glow(color: Color) -> StandardMaterial3D:
	var mat := _flat(color)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	return mat
