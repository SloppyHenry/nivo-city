class_name TunnelLooks
extends RefCounted
## Materials of the tunnel surfaces ([TunnelMesher], [TunnelPortal]) and of bridges when a
## map starts without any (the build mode takes materials from the loaded city otherwise).

const LABELS: Array[String] = ["Tunnel", "TunnelLicht", "Portal", "PortalLicht"]

static var _cache := {}


## Material for surface [param label]; null if it is no tunnel or bridge surface.
static func material(label: String) -> Material:
	if _cache.has(label):
		return _cache[label]
	var m: StandardMaterial3D = null
	match label:
		"Tunnel":
			m = _flat(NeonPalette.TUNNEL_WALL)
			# Dark inside: the sky doesn't light the tube, only the band and the cars do.
			m.disable_ambient_light = true
			m.roughness = 1.0
		"Portal":
			m = _flat(NeonPalette.TUNNEL_PORTAL)
		"Bruecke":
			m = _flat(NeonPalette.BRIDGE)
		"TunnelLicht", "PortalLicht":
			m = _glow(NeonPalette.TUNNEL_LIGHT)
			m.emission_energy_multiplier = 0.55
		"BrueckeLicht":
			m = _glow(NeonPalette.BRIDGE_GLOW)
	_cache[label] = m
	return m


## Underground view: tunnel walls glow in [constant NeonPalette.TUNNEL_SHOW] and are drawn
## through the terrain.
static func show_underground(on: bool) -> void:
	var m := material("Tunnel") as StandardMaterial3D
	m.emission_enabled = on
	m.emission = NeonPalette.TUNNEL_SHOW
	m.emission_energy_multiplier = 0.6
	for label: String in ["Tunnel", "TunnelLicht"]:
		(material(label) as StandardMaterial3D).no_depth_test = on


static func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _glow(color: Color) -> StandardMaterial3D:
	var m := _flat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.0
	return m
