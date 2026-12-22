class_name CitizenFright
extends RefCounted
## Frightened face on the monitor head while someone gets out of the way or runs off
## ([method CitizenReact.frightened]). Several faces, so not everybody looks the same.

const META := &"fright"


## Shows or removes the face for reaction [param code]; a knocked-out person keeps the K.O.
static func show_on(body: CitizenBody, code: int) -> void:
	var on := CitizenReact.frightened(code) and not body.has_meta(&"ko")
	if on == body.has_meta(META):
		return
	if not on:
		body.remove_meta(META)
		body.show_face("neutral")
		return
	var cell: String = MonitorFrightCells.NAMES[randi() % MonitorFrightCells.NAMES.size()]
	body.set_meta(META, cell)
	body.show_face(cell, false)
