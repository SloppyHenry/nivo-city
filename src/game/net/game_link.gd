class_name GameLink
extends RefCounted
## One end of the connection between client and server. Sending goes through
## [method send_request]; received messages come through [signal message_received], but only
## during [method poll]. Subclasses decide the transport ([LocalLink], [NetLink]).

## A validated message from the other side arrived.
signal message_received(msg: Dictionary)
## The connection is closed (network connections only; [LocalLink] never reports this).
@warning_ignore("unused_signal")
signal closed(reason: String)

## Number of discarded (broken) messages on this end, sent as well as received.
var dropped: int = 0


## Sends [param msg] to the other side; false if it was discarded.
func send_request(msg: Dictionary) -> bool:
	push_error("GameLink.send_request nicht umgesetzt: %s" % str(msg.get("typ", "?")))
	return false


## Delivers due messages; the owner calls this once per frame.
func poll() -> void:
	push_error("GameLink.poll nicht umgesetzt")


## Ends the connection; a reason goes to the other side if the transport supports it.
func close(_reason: String = "") -> void:
	pass


## true once nothing is sent or received anymore.
func is_closed() -> bool:
	return false


## Counts and reports a discarded message.
func _drop(reason: String) -> void:
	dropped += 1
	push_warning("Nachricht verworfen: %s" % reason)
