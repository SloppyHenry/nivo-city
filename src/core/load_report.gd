class_name LoadReport
extends RefCounted
## Fortschrittsmeldungen langer, synchroner Aufbauschritte an den Ladebildschirm. Ohne
## Empfänger (Werkzeuge, Tests) passiert nichts.

## Empfänger `func(text: String, fraction: float)`; leer = niemand hört zu.
static var sink: Callable = Callable()


## Meldet den Schritt [param text] bei Gesamtfortschritt [param fraction] (0..1).
static func step(text: String, fraction: float) -> void:
	if sink.is_valid():
		sink.call(text, fraction)
