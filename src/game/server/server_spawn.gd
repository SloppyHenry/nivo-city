class_name ServerSpawn
extends RefCounted
## Startstelle neuer Spieler im Mehrspieler: die Straße am Spielerstart der Karte (ohne
## gesetzten Start: an der Kartenmitte). Nur von hier aus gilt ihre erste Bewegung.


## Abschnitt `lage` {x, z, yaw, modus}.
static func of(map: MapData) -> Dictionary:
	var at := BuildPlayer.start_point(map, Vector2(map.bounds.get_center()))
	var street := MapGeometry.nearest_street(map, at)
	if street.is_empty():
		return {"x": at.x, "z": at.y, "yaw": 0.0, "modus": PlayerModeSwitch.Mode.FUSS}
	var pos: Vector2 = street["pos"]
	var dir: Vector2 = street["dir"]
	var yaw := atan2(dir.x, dir.y)
	return {"x": pos.x, "z": pos.y, "yaw": yaw, "modus": PlayerModeSwitch.Mode.AUTO}
