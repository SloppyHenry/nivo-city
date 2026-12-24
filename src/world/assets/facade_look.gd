class_name FacadeLook
extends RefCounted
## Own glow for the facades of single models that the common one ([method
## BuildingAssets.brighten_windows]) would blow out: large panes keep the shades of the model
## (they hint at the room behind them) and glow softly, bright sign boards stay readable.
## Also used for the mid and far stage. Main thread only.

## Model key -> {panes: emission strength of the window light, cream: how far its shades move
## towards warm cream, signs: {material: emission strength}}.
const LOOKS: Dictionary[String, Dictionary] = {
	"freizeit/xxl_kino": {"panes": 0.5, "cream": 0.25, "signs": {"vx_neon_ffe6b8": 0.6}},
}

static var _made: Dictionary = {}


static func has(model: String) -> bool:
	return LOOKS.has(model)


## Sets the materials of [param model] on [param mesh].
static func apply(mesh: ArrayMesh, model: String) -> void:
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat != null:
			mesh.surface_set_material(i, _made_for(mat, LOOKS[model]))


static func _made_for(mat: StandardMaterial3D, look: Dictionary) -> StandardMaterial3D:
	if _made.has(mat):
		return _made[mat]
	var out := mat
	var signs: Dictionary = look["signs"]
	if mat.resource_name.contains(BuildingAssets.WINDOW_LIGHT):
		out = _pane(mat, look)
	elif signs.has(mat.resource_name):
		out = mat.duplicate() as StandardMaterial3D
		out.emission_energy_multiplier = signs[mat.resource_name]
	_made[mat] = out
	_made[out] = out
	return out


static func _pane(mat: StandardMaterial3D, look: Dictionary) -> StandardMaterial3D:
	var tone := Color(mat.albedo_color, 1.0).lerp(NeonPalette.LAMP_WARM, look["cream"])
	var out := mat.duplicate() as StandardMaterial3D
	out.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	out.albedo_color = tone
	out.emission = tone
	out.emission_energy_multiplier = look["panes"]
	return out
