class_name MapMatch
extends RefCounted
## Finds the own map that matches a server's map (checksum of karte.json).


## Map folder for a server's [param karte] value; "" if no map matches.
static func find(karte: Dictionary) -> String:
	var wanted := str(karte.get("pruefsumme", ""))
	if wanted.is_empty():
		return ""
	var candidates: Array[String] = []
	var own := MapLibrary.user_dir(str(karte.get("id", "")))
	if not own.is_empty():
		candidates.append(own)
	candidates.append(MapSource.NEONTAL_DIR)
	for entry: Dictionary in MapLibrary.list():
		candidates.append(MapLibrary.user_dir(str(entry["id"])))
	for dir: String in candidates:
		if SaveGame.map_checksum(dir) == wanted:
			return dir
	return ""


## Message when no map matches.
static func mismatch_text(karte: Dictionary) -> String:
	var name := str(karte.get("name", "?")).left(60)
	return (
		"Die Karte „%s“ des Servers fehlt hier oder weicht ab. " % name
		+ "Beide Seiten brauchen dieselbe karte.json."
	)
