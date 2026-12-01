class_name MapMatch
extends RefCounted
## Findet die eigene Karte, die der Karte eines Servers gleicht (Prüfsumme der karte.json).


## Kartenordner zur Angabe [param karte] eines Servers; "" wenn keine Karte passt.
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


## Meldung, wenn keine Karte passt.
static func mismatch_text(karte: Dictionary) -> String:
	var name := str(karte.get("name", "?")).left(60)
	return (
		"Die Karte „%s“ des Servers fehlt hier oder weicht ab. " % name
		+ "Beide Seiten brauchen dieselbe karte.json."
	)
