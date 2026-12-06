class_name NetDial
extends RefCounted
## Picks the transport for a typed address: code, link or server ID via
## [IrohGameLink], everything else via [NetLink] (WebSocket, address and port).


## null if the address is unusable (or, for codes, the library is missing).
static func dial(text: String, default_port: int) -> GameLink:
	if FernAddress.is_fern(text):
		var net: NetworkSettings = Settings.data.network
		return IrohGameLink.dial(text, FernStore.password(text), net.relay_only)
	return NetLink.dial(text, default_port)


## Error text for an address for which [method dial] returned null.
static func problem(text: String) -> String:
	if FernAddress.is_fern(text) and not FernAddress.available():
		return FernAddress.NO_LIBRARY
	return "Die Adresse „%s“ ist unbrauchbar" % text
