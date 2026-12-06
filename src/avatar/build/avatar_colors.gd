class_name AvatarColors
extends RefCounted
## Color roles of the figures (light roles from Blender) → color lists from NeonPalette.

const CASES: Array[Color] = [
	NeonPalette.METAL_DARK,
	NeonPalette.METAL,
	NeonPalette.STONE,
	NeonPalette.ROOF_PROP,
	NeonPalette.SIGN_PANEL,
	NeonPalette.BRIDGE,
]
## Role → list that the index in AvatarConfig.colors picks from.
const LISTS: Dictionary = {
	"haut": NeonPalette.SKIN_TONES,
	"haar": NeonPalette.HAIR_COLORS,
	"oberteil": NeonPalette.CLOTHING,
	"unterteil": NeonPalette.CLOTHING,
	"jacke": NeonPalette.CLOTHING,
	"schuhe": NeonPalette.CLOTHING,
	"kopfbedeckung": NeonPalette.CLOTHING,
	"gehaeuse": CASES,
	"neon": NeonPalette.NEON_COLORS,
	"gesicht": NeonPalette.NEON_COLORS,
}
## Abgeleitete Rollen: Rolle → [Grundrolle, Helligkeitsfaktor].
const DERIVED: Dictionary = {
	"haut_schatten": ["haut", 0.8],
	"haar_ansatz": ["haar", 0.7],
	"oberteil_schatten": ["oberteil", 0.75],
	"unterteil_schatten": ["unterteil", 0.75],
	"jacke_schatten": ["jacke", 0.75],
	"kopfbedeckung_schatten": ["kopfbedeckung", 0.75],
	"gehaeuse_rahmen": ["gehaeuse", 0.7],
}

var _cache: Dictionary = {}


static func color_count(role: String) -> int:
	return (LISTS[role] as Array).size()


static func color_of(role: String, index: int) -> Color:
	var list: Array = LISTS[role]
	return list[posmod(index, list.size())]


## Material for a role; null = keep the original material.
func material(role: String, colors: Dictionary) -> Material:
	var base: String = role
	var factor := 1.0
	if DERIVED.has(role):
		base = DERIVED[role][0]
		factor = DERIVED[role][1]
	if not LISTS.has(base) or base == "gesicht":
		return null
	var col: Color = color_of(base, int(colors.get(base, 0)))
	var key := "%s_%s_%.2f" % [base, col.to_html(), factor]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(1.0 - factor)
	m.roughness = 0.85
	if base == "neon":
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = NeonPalette.GLOW_ENERGY_DEFAULT
	_cache[key] = m
	return m
