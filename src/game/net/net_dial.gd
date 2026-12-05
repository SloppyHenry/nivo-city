class_name NetDial
extends RefCounted
## Wählt den Weg zu einer eingetippten Adresse: Code, Link oder Server-ID über
## [IrohGameLink], alles andere über [NetLink] (WebSocket, Adresse und Port).


## null, wenn die Adresse nicht taugt (oder für Codes die Bibliothek fehlt).
static func dial(text: String, default_port: int) -> GameLink:
	if FernAddress.is_fern(text):
		var net: NetworkSettings = Settings.data.network
		return IrohGameLink.dial(text, FernStore.password(text), net.relay_only)
	return NetLink.dial(text, default_port)


## Fehlertext für eine Adresse, zu der [method dial] null lieferte.
static func problem(text: String) -> String:
	if FernAddress.is_fern(text) and not FernAddress.available():
		return FernAddress.NO_LIBRARY
	return "Die Adresse „%s“ ist unbrauchbar" % text
