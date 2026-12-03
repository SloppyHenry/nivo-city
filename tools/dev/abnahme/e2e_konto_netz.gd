extends RefCounted
## Konten-Anfragen der headless Ende-zu-Ende-Clients (G1d) über das Netz.

const PW := "e2e-passwort-123"


## Gemerkte Sitzung bei [param server] (dann mit `gemerkt`), sonst [method account] und merken.
static func session(parent: Node, url: String, name: String, server: String) -> Dictionary:
	var kept := SessionStore.read(server)
	if not kept.is_empty():
		kept["gemerkt"] = true
		return kept
	var result: Dictionary = await account(parent, url, name)
	if result.has("konto"):
		SessionStore.store(server, result)
	return result


## Konto [param name] an [param url]: registrieren, bei vergebenem Namen anmelden.
static func account(parent: Node, url: String, name: String) -> Dictionary:
	var email := "%s@e2e.test" % name.to_lower()
	var result: Dictionary = await ask(
		parent, url, AccountMessage.register(1, name, email, PW, true)
	)
	if str(result.get("feld", "")) == "nick":
		result = await ask(parent, url, AccountMessage.login(1, name, PW, true))
	return result


static func wrong_password(parent: Node, url: String, name: String) -> Dictionary:
	return await ask(parent, url, AccountMessage.login(1, name, "falsch-falsch-1", false))


## Eine Konten-Anfrage an [param url] über eine eigene Verbindung; wartet höchstens 10 s.
static func ask(parent: Node, url: String, msg: Dictionary) -> Dictionary:
	var asker := AccountClient.new()
	parent.add_child(asker)
	var got: Array[Dictionary] = []
	asker.finished.connect(func(r: Dictionary) -> void: got.append(r))
	var refused := asker.open_remote(url, 0)
	if refused.is_empty():
		asker.send(msg)
		var until := Time.get_ticks_msec() + 10000
		while got.is_empty() and Time.get_ticks_msec() < until:
			await parent.get_tree().process_frame
	asker.queue_free()
	return got[0] if not got.is_empty() else {"feld": "", "text": refused}
