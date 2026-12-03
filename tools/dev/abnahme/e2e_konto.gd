extends RefCounted
## Konten-Hilfen für die Ende-zu-Ende-Werkzeuge (G1d).

const PW := "e2e-passwort-123"


## Eigene lokale Konten und Sitzungen, die nie die echten Stände übernehmen.
static func prepare_local() -> void:
	LocalAccounts.root = "user://konten_lokal_e2e"
	LocalAccounts.old_saves = SaveGame.root
	LocalAccounts.old_avatar = AvatarStore.path
	SessionStore.path = "user://sitzungen_e2e.json"
	DirAccess.remove_absolute(SessionStore.path)
	DirAccess.remove_absolute("user://konten_lokal_e2e/konten.json")


## Registrier-Felder der Maske [param mask] füllen.
static func fill(mask: Node, nick: String, email: String) -> void:
	var edits: Dictionary = mask.get("edits")
	(edits["nick"] as LineEdit).text = nick
	(edits["email"] as LineEdit).text = email
	(edits["passwort"] as LineEdit).text = PW
	(edits["bestaetigung"] as LineEdit).text = PW


## Wartet, bis [param node] weg ist (höchstens 300 Frames).
static func until_gone(node: Variant, tree: SceneTree) -> void:
	for i: int in 300:
		if not is_instance_valid(node) or (node as Node).is_queued_for_deletion():
			return
		await tree.process_frame
