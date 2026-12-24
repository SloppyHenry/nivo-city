class_name DiscoBall
extends Node3D
## The mirror balls of a lamp list (`technik_json`, art `discokugel`): they hang from the
## ceiling and turn with the music. No lamp of the rules, so [LightRig] only carries them.

const KIND := "discokugel"
## Turns per minute; a disco ball is slow.
const RPM := 1.5

var _ball: Node3D


## One node per ball in [param lamps]; [param path]: its model.
static func all(lamps: Array, path: String) -> Array[DiscoBall]:
	var out: Array[DiscoBall] = []
	for lamp: Dictionary in lamps:
		if str(lamp["art"]) != KIND or not ResourceLoader.exists(path):
			continue
		var node := DiscoBall.new()
		var model := (load(path) as PackedScene).instantiate() as Node3D
		node.add_child(model)
		node._ball = GlbMeta.find_part(model, "_kugel") as Node3D
		var at: Array = lamp["pos"]
		node.position = Vector3(float(at[0]), float(at[2]), -float(at[1]))
		out.append(node)
	return out


## Stands as at [param pos_ms] of the track, the same for everybody.
func turn(pos_ms: int) -> void:
	if _ball != null:
		_ball.rotation.y = fmod(pos_ms / 60000.0 * RPM, 1.0) * TAU
