class_name GameLink
extends RefCounted
## Ein Ende der Verbindung zwischen Client und Server. Gesendet wird mit
## [method send_request], Empfangenes kommt über [signal message_received], aber nur
## während [method poll]. Unterklassen bestimmen den Weg ([LocalLink], [NetLink]).

## Eine geprüfte Nachricht der Gegenseite ist angekommen.
signal message_received(msg: Dictionary)
## Die Verbindung ist zu (nur Netzverbindungen; [LocalLink] meldet das nie).
@warning_ignore("unused_signal")
signal closed(reason: String)

## Anzahl verworfener (kaputter) Nachrichten dieses Endes, gesendet wie empfangen.
var dropped: int = 0


## Schickt [param msg] an die Gegenseite; false, wenn sie verworfen wurde.
func send_request(msg: Dictionary) -> bool:
	push_error("GameLink.send_request nicht umgesetzt: %s" % str(msg.get("typ", "?")))
	return false


## Stellt fällige Nachrichten zu; der Besitzer ruft das einmal je Frame.
func poll() -> void:
	push_error("GameLink.poll nicht umgesetzt")


## Verbindung beenden; ein Grund geht an die Gegenseite, wenn der Weg das kann.
func close(_reason: String = "") -> void:
	pass


## true, sobald nichts mehr gesendet oder empfangen wird.
func is_closed() -> bool:
	return false


## Zählt und meldet eine verworfene Nachricht.
func _drop(reason: String) -> void:
	dropped += 1
	push_warning("Nachricht verworfen: %s" % reason)
