extends InteriorHome
## A home without the streamer for `home_parts_shot.gd`: only its room and furnishing.

var shown_room: InteriorRoom


func room() -> InteriorRoom:
	return shown_room


func is_inside() -> bool:
	return true
