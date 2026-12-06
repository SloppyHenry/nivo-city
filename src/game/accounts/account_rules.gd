class_name AccountRules
extends RefCounted
## Validation rules for registration and login. Every check returns "" or the reason.

const MIN_PASSWORD := 10
const MAX_PASSWORD := 128
const MAX_EMAIL := 254
const EMAIL_PATTERN := "^[^@\\s]+@[^@\\s.]+(\\.[^@\\s.]+)*\\.[^@\\s.]{2,}$"


## Nick per [PlayerName]; uniqueness is checked by [AccountStore].
static func nick_problem(nick: String) -> String:
	return PlayerName.problem(nick)


static func email_problem(email: String) -> String:
	var text := email.strip_edges()
	if text.is_empty():
		return "Bitte eine E-Mail-Adresse angeben."
	if text.length() > MAX_EMAIL or RegEx.create_from_string(EMAIL_PATTERN).search(text) == null:
		return "Diese E-Mail-Adresse sieht nicht richtig aus."
	return ""


static func password_problem(password: String) -> String:
	if password.length() < MIN_PASSWORD:
		return "Das Passwort braucht mindestens %d Zeichen." % MIN_PASSWORD
	if password.length() > MAX_PASSWORD:
		return "Das Passwort ist zu lang (höchstens %d Zeichen)." % MAX_PASSWORD
	return ""


static func confirm_problem(password: String, confirm: String) -> String:
	return "" if password == confirm else "Die beiden Passwörter sind verschieden."


## Comparison form of nick and email (case-insensitive).
static func key_of(text: String) -> String:
	return text.strip_edges().to_lower()


## First error of a registration as {feld, text}; {} if everything is fine.
static func registration_problem(
	nick: String, email: String, password: String, confirm: String
) -> Dictionary:
	var checks := [
		["nick", nick_problem(nick)],
		["email", email_problem(email)],
		["passwort", password_problem(password)],
		["bestaetigung", confirm_problem(password, confirm)],
	]
	for check: Array in checks:
		if not str(check[1]).is_empty():
			return {"feld": check[0], "text": check[1]}
	return {}
