class_name AccountDesk
extends RefCounted
## Account requests at the server before `hallo` ([AccountMessage]), including takeover of old players.


## Responses to an account request; [param players] is the player list of [ServerCore].
static func answer(
	accounts: AccountService, players: Dictionary, msg: Dictionary
) -> Array[Dictionary]:
	if accounts == null:
		return [GameMessage.error(AccountMessage.ERR_ACCOUNT, AccountMessage.NO_ACCOUNTS, msg)]
	var stay := int(msg.get("bleiben", 0)) != 0
	var result := {}
	match str(msg["typ"]):
		AccountMessage.REGISTRIEREN:
			result = _register(accounts, players, msg, stay)
		AccountMessage.ANMELDEN:
			result = accounts.login(str(msg["kennung"]), str(msg["passwort"]), stay)
		_:
			accounts.logout(str(msg["sitzung"]))
	return [AccountMessage.reply(msg, result)]


static func _register(
	accounts: AccountService, players: Dictionary, msg: Dictionary, stay: bool
) -> Dictionary:
	var nick := str(msg["nick"]).strip_edges()
	if LegacyClaim.blocked(players, nick, str(msg.get("alter_schluessel", ""))):
		return {"feld": "nick", "text": "Dieser Name gehört einem Spieler von früher."}
	var result := accounts.register(nick, str(msg["email"]), str(msg["passwort"]), stay)
	if result.has("konto"):
		LegacyClaim.move(players, nick, str(result["konto"]))
	return result


## Like [method answer], but the account service hashes passwords in the background
## ([member AccountService.threaded]); [param done] receives the responses.
static func answer_async(
	accounts: AccountService, players: Dictionary, msg: Dictionary, done: Callable
) -> void:
	var typ := str(msg["typ"])
	if accounts == null or typ == AccountMessage.ABMELDEN:
		done.call(answer(accounts, players, msg))
		return
	var stay := int(msg.get("bleiben", 0)) != 0
	var reply := func(result: Dictionary) -> void:
		var answers: Array[Dictionary] = [AccountMessage.reply(msg, result)]
		done.call(answers)
	if typ == AccountMessage.ANMELDEN:
		accounts.login_async(str(msg["kennung"]), str(msg["passwort"]), stay, reply)
		return
	var nick := str(msg["nick"]).strip_edges()
	if LegacyClaim.blocked(players, nick, str(msg.get("alter_schluessel", ""))):
		reply.call({"feld": "nick", "text": "Dieser Name gehört einem Spieler von früher."})
		return
	var moved := func(result: Dictionary) -> void:
		if result.has("konto"):
			LegacyClaim.move(players, nick, str(result["konto"]))
		reply.call(result)
	accounts.register_async(nick, str(msg["email"]), str(msg["passwort"]), stay, moved)
