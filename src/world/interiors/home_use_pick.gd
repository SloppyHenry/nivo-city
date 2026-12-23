class_name HomeUsePick
extends RefCounted
## What one can do at a piece of furniture right now: its own use (sit, lamp, snack) and its
## controls ([HomeParts]). Of several the one nearest to the middle of the view is meant, so
## looking at the lower door of a fridge opens that one.

## The own use of a piece counts as this much nearer to the middle of the view (rad).
const MAIN_BIAS := 0.06
const DOT_SIZE := 0.035
## Uses that need an open door: the snack is behind it.
const BEHIND_DOOR := "kuehlschrank"
const HOB := "herd"
const PULL: Array[String] = ["schublade", "korb", "waschmittelfach", "tastatur_auszug"]


## Everything to do at [param node]: `[{teil, text, at}]`, `teil` "" = the piece itself.
## [param main]: verb of the own use, "" without one.
static func options(node: Node3D, teil: String, use: String, main: String) -> Array:
	var out: Array = []
	var shown: Dictionary = node.get_meta(HomeParts.SHOWN, {})
	var controls := HomeParts.controls(teil)
	var has_door := false
	var open := false
	var has_plate := false
	for c: Dictionary in controls:
		if str(c["art"]) == HomeParts.DEVICE and use in HomeParts.MAIN_USES:
			continue
		if str(c["id"]).begins_with(HomeParts.BASKET) and not bool(shown.get(HomeParts.DOOR, true)):
			continue
		var on := bool(shown.get(c["id"], c["an"]))
		has_door = has_door or str(c["art"]) == HomeParts.OPENS
		open = open or (on and str(c["art"]) == HomeParts.OPENS)
		has_plate = has_plate or str(c["art"]) == "platte"
		out.append({"teil": str(c["id"]), "text": verb(c, on), "at": place(node, c)})
	var shut := use == BEHIND_DOOR and has_door and not open
	if not main.is_empty() and not shut and not (use == HOB and has_plate):
		out.push_front({"teil": "", "text": main, "at": _middle(node, teil)})
	return out


## The option meant by the view of [param cam]; the first without a camera.
static func choose(all: Array, cam: Camera3D) -> Dictionary:
	if all.is_empty():
		return {}
	if all.size() == 1 or cam == null:
		return all[0]
	var best: Dictionary = all[0]
	var best_a := INF
	var ahead := -cam.global_basis.z
	for o: Dictionary in all:
		var angle := ahead.angle_to((o["at"] as Vector3) - cam.global_position)
		if str(o["teil"]).is_empty():
			angle -= MAIN_BIAS
		if angle < best_a:
			best_a = angle
			best = o
	return best


static func verb(c: Dictionary, on: bool) -> String:
	var name := str(c["name"])
	match str(c["art"]):
		HomeParts.OPENS:
			for start: String in PULL:
				if str(c["id"]).begins_with(start):
					return name + (" zuschieben" if on else " aufziehen")
			return name + (" schließen" if on else " öffnen")
		HomeParts.TUB:
			return "Wasser ablassen" if on else "Wasser einlassen"
		HomeParts.PRESS:
			return "Spülen"
		"waesche":
			return "Wäsche abnehmen" if on else "Wäsche aufhängen"
	return name + (" aus" if on else " an")


## Global place of control [param c]; drawers and doors carry it along only roughly.
static func place(node: Node3D, c: Dictionary) -> Vector3:
	var at: Array = c["ort"]
	return HomeUseAim.placement(node) * Vector3(float(at[0]), float(at[1]), float(at[2]))


static func _middle(node: Node3D, teil: String) -> Vector3:
	var up := Vector3.UP * minf(HomeUseAim.height(teil) * 0.6, 1.2)
	return HomeUseAim.placement(node) * up


## A small amber dot on the control that is meant.
static func dot() -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = DOT_SIZE * 0.5
	ball.height = DOT_SIZE
	ball.radial_segments = 10
	ball.rings = 5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(NeonPalette.WINDOW_WARM, 0.8)
	mat.no_depth_test = true
	ball.material = mat
	var out := MeshInstance3D.new()
	out.name = "NutzPunkt"
	out.mesh = ball
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.top_level = true
	out.visible = false
	return out
