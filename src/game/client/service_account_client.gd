class_name ServiceAccountClient
extends Node
## Konten beim Verwaltungsdienst eines Servers (G1e): spricht HTTP(S) mit der Spiel-API
## (`<konten_url>/registrieren`, `/anmelden`, `/bestaetigen`, `/code_neu`, `/vergessen`,
## `/passwort_neu`). Ergebnis wie [AccountClient]: Erfolg ohne `feld`, sonst {feld, text}.

signal finished(result: Dictionary)

const WAIT_SECONDS := 15.0
const INSECURE_TEXT := "Passwörter gehen nur über HTTPS oder an diesen Rechner."
const SILENT_TEXT := "Die Server-Verwaltung antwortet nicht."
const LOOPBACK: Array[String] = ["127.0.0.1", "localhost", "[::1]"]
const PATHS: Array[String] = [
	"registrieren", "anmelden", "bestaetigen", "code_neu", "vergessen", "passwort_neu"
]

var _http := HTTPRequest.new()
var _base: String = ""


## "" wenn [param url] Passwörter tragen darf (HTTPS oder dieser Rechner), sonst der Grund.
static func insecure(url: String) -> String:
	if url.begins_with("https://"):
		return ""
	if url.begins_with("http://"):
		var host := url.trim_prefix("http://").get_slice("/", 0)
		host = host.get_slice(":", 0) if not host.begins_with("[") else host.get_slice("]", 0) + "]"
		if host in LOOPBACK:
			return ""
	return INSECURE_TEXT


## Wandelt eine [AccountMessage]-Anfrage in (Pfad, Körper) für die Spiel-API.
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


## Ergebnis aus HTTP-Code und Antworttext.
static func result_of(code: int, body: String) -> Dictionary:
	var data: Variant = JSON.parse_string(body)
	var d: Dictionary = data if data is Dictionary else {}
	if code == 200:
		return d
	if d.has("text"):
		return {"feld": str(d.get("feld", "")), "text": str(d["text"])}
	return {"feld": "", "text": SILENT_TEXT if code == 0 else "Fehler %d" % code}


## "" oder der Grund, warum es mit [param url] nicht geht.
func open(url: String) -> String:
	_base = url.strip_edges().trim_suffix("/")
	return insecure(_base)


func _ready() -> void:
	_http.timeout = WAIT_SECONDS
	_http.request_completed.connect(_on_completed)
	add_child(_http)


## Schickt [param body] an [param path] (einer aus [constant PATHS]).
func call_api(path: String, body: Dictionary) -> void:
	assert(path in PATHS)
	var headers := PackedStringArray(["Content-Type: application/json"])
	var url := "%s/%s" % [_base, path]
	if _http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		finished.emit({"feld": "", "text": SILENT_TEXT})


## Wie [method AccountClient.send] für Anmelden und Registrieren.
func send(msg: Dictionary) -> void:
	var req := request_of(msg)
	call_api(str(req[0]), req[1])


func _on_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var ok := result == HTTPRequest.RESULT_SUCCESS
	finished.emit(result_of(code if ok else 0, body.get_string_from_utf8()))
