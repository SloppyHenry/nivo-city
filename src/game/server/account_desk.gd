class_name AccountDesk
extends RefCounted
## Konten-Anfragen am Server vor dem `hallo` ([AccountMessage]) samt Übernahme alter Spieler.


## Antworten auf eine Konten-Anfrage; [param players] ist die Spielerliste von [ServerCore].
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
