class_name ServiceAccountClient
extends Node
## Accounts at a server's admin service: talks HTTP(S) to the game API
## (`<konten_url>/registrieren`, `/anmelden`, `/bestaetigen`, `/code_neu`, `/vergessen`,
## `/passwort_neu`). Result like [AccountClient]: success without `feld`, otherwise {feld, text}.
## With [member coordinator] the same calls go to the coordinator's central accounts
## (`/konto/anmelden`, `/konto/registrieren`, `/konto/vergessen`, `/konto/zuruecksetzen`);
## the token is valid only for [member target] (`wss://…` or `nivo://join/<id>`, see
## docs/multiplayer/REMOTE_ACCESS.md).

signal finished(result: Dictionary)

const WAIT_SECONDS := 15.0
const INSECURE_TEXT := "Passwörter gehen nur über HTTPS oder im Heimnetz."
const SILENT_TEXT := "Die Server-Verwaltung antwortet nicht."
const LOOPBACK: Array[String] = ["127.0.0.1", "localhost", "[::1]"]
const PATHS: Array[String] = [
	"registrieren", "anmelden", "bestaetigen", "code_neu", "vergessen", "passwort_neu"
]

## Central accounts at the coordinator instead of the server's game API.
var coordinator: bool = false
## Server the token is meant for (only with [member coordinator]).
var target: String = ""

var _http := HTTPRequest.new()
var _base: String = ""


## "" if [param url] may carry passwords (HTTPS or home network), otherwise the reason.
static func insecure(url: String) -> String:
	if url.begins_with("https://"):
		return ""
	if url.begins_with("http://"):
		var host := url.trim_prefix("http://").get_slice("/", 0)
		host = host.get_slice(":", 0) if not host.begins_with("[") else host.get_slice("]", 0) + "]"
		if host in LOOPBACK or ServerAddress.is_home_host(host):
			return ""
	return INSECURE_TEXT


## Converts an [AccountMessage] request into (path, body) for the game API.
static func request_of(msg: Dictionary) -> Array:
	var stay := bool(msg.get("bleiben", 0))
	if str(msg["typ"]) == AccountMessage.ANMELDEN:
		var body := {"kennung": msg["kennung"], "passwort": msg["passwort"], "bleiben": stay}
		return ["anmelden", body]
	return [
		"registrieren",
		{
			"nick": msg["nick"],
			"email": msg["email"],
			"passwort": msg["passwort"],
			"einladung": str(msg.get("einladung", "")),
			"bleiben": stay,
		}
	]


## (path, body) at the coordinator for a call to the game API; [] = does not exist there.
static func coordinator_call(path: String, body: Dictionary, server: String) -> Array:
	match path:
		"anmelden":
			var b := {"name": body["kennung"], "passwort": body["passwort"], "server": server}
			return ["konto/anmelden", b]
		"registrieren":
			var b := {
				"name": body["nick"],
				"email": body["email"],
				"passwort": body["passwort"],
				"datenschutz": bool(body.get("datenschutz", false)),
				"server": server,
			}
			return ["konto/registrieren", b]
		"vergessen":
			return ["konto/vergessen", {"name": body["kennung"]}]
		"passwort_neu":
			var b := {"name": body["kennung"], "code": body["code"], "passwort": body["passwort"]}
			return ["konto/zuruecksetzen", b]
	return []


## Session from a coordinator token: {konto, nick, sitzung, ablauf, bestaetigt}.
## The content (`sub`, `name`, `exp`) is Base64url JSON before the dot; it is verified at the server.
static func login_of_token(token: String) -> Dictionary:
	var part := token.get_slice(".", 0).replace("-", "+").replace("_", "/")
	while part.length() % 4 != 0:
		part += "="
	var data: Variant = JSON.parse_string(Marshalls.base64_to_raw(part).get_string_from_utf8())
	if not data is Dictionary or not (data as Dictionary).has("sub"):
		return {"feld": "", "text": "Antwort des Koordinators nicht lesbar."}
	var d: Dictionary = data
	return {
		"konto": "k%d" % int(d["sub"]),
		"nick": str(d.get("name", "")),
		"sitzung": token,
		"ablauf": int(d.get("exp", 0)),
		"bestaetigt": true,
	}


## Result from HTTP code and response text.
static func result_of(code: int, body: String) -> Dictionary:
	var data: Variant = JSON.parse_string(body)
	var d: Dictionary = data if data is Dictionary else {}
	if code == 200:
		return d
	if d.has("text"):
		return {"feld": str(d.get("feld", "")), "text": str(d["text"])}
	return {"feld": "", "text": SILENT_TEXT if code == 0 else "Fehler %d" % code}


## "" or the reason why it does not work with [param url].
func open(url: String) -> String:
	_base = url.strip_edges().trim_suffix("/")
	return insecure(_base)


func _ready() -> void:
	_http.timeout = WAIT_SECONDS
	_http.request_completed.connect(_on_completed)
	add_child(_http)


## Sends [param body] to [param path] (one of [constant PATHS]).
func call_api(path: String, body: Dictionary) -> void:
	assert(path in PATHS)
	if coordinator:
		var mapped := coordinator_call(path, body, target)
		if mapped.is_empty():
			finished.emit({"feld": "", "text": "Beim Koordinator nicht nötig."})
			return
		path = str(mapped[0])
		body = mapped[1]
	var headers := PackedStringArray(["Content-Type: application/json"])
	var url := "%s/%s" % [_base, path]
	if _http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		finished.emit({"feld": "", "text": SILENT_TEXT})


## Like [method AccountClient.send] for logging in and registering.
func send(msg: Dictionary) -> void:
	var req := request_of(msg)
	if msg.has("datenschutz"):
		req[1]["datenschutz"] = bool(msg["datenschutz"])
	call_api(str(req[0]), req[1])


func _on_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var ok := result == HTTPRequest.RESULT_SUCCESS
	var r := result_of(code if ok else 0, body.get_string_from_utf8())
	if coordinator and r.has("token") and not r.has("feld"):
		r = login_of_token(str(r["token"]))
	finished.emit(r)
