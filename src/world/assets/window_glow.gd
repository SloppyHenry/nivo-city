class_name WindowGlow
extends RefCounted
## Window light of the city buildings: brightness of the near and far stage and the mood of
## the panes ([BuildingAssets] bakes it into the meshes).

## Name part of the window light material, emission strength (as bright as the far texture).
const NAME := "glaslicht"
const ENERGY := 0.8
const FERN_FACADE := "vx_fern_"
const FERN_ENERGY := 0.6  # far facade emission (`vx_fern_*`), otherwise overexposed

static var _bright: Dictionary = {}
static var _homely: Dictionary = {}


## Window light bright and opaque: otherwise near is much darker than the far texture
## and the windows seemed to go out when getting closer. Opaque saves the prepass.
static func brighten(mesh: ArrayMesh, model: String = "") -> void:
	if YardModels.YARDS.has(model):  # its rooms show ([YardView])
		for i: int in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null:
				mesh.surface_set_material(i, InteriorLook.inside_material(mat))
		return
	if not FacadeLook.has(model):
		_set_energy(mesh, NAME, ENERGY, true)
	warm(mesh, model)


## The far facade: weaker emission, windows in the same mood.
static func far(mesh: ArrayMesh, model: String) -> void:
	_set_energy(mesh, FERN_FACADE, FERN_ENERGY, false)
	warm(mesh, model)


## Window panes in the mood of [model] ([method NeonPalette.home_window]) instead of
## the GLB cyan/pink/green; neon signs and screens keep their color.
static func warm(mesh: ArrayMesh, model: String = "") -> void:
	if FacadeLook.has(model):
		FacadeLook.apply(mesh, model)
		return
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or not mat.resource_name.contains(NAME):
			continue
		var key := [mat, model]
		if not _homely.has(key):
			var tone := NeonPalette.home_window(mat.albedo_color, model)
			var homely := mat.duplicate() as StandardMaterial3D
			homely.albedo_color = Color(tone, mat.albedo_color.a)
			homely.emission = tone
			_homely[key] = homely
		mesh.surface_set_material(i, _homely[key])


## Materials with [part] in their name get emission strength [energy]; [opaque] makes them opaque.
static func _set_energy(mesh: ArrayMesh, part: String, energy: float, opaque: bool) -> void:
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or not mat.resource_name.contains(part):
			continue
		if not _bright.has(mat):
			var lit := mat.duplicate() as StandardMaterial3D
			if opaque:
				lit.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				lit.albedo_color.a = 1.0
			lit.emission_energy_multiplier = energy
			_bright[mat] = lit
		mesh.surface_set_material(i, _bright[mat])
