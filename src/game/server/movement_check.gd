class_name MovementCheck
extends RefCounted
## Prüft gemeldete Wege gegen einen Wegvorrat je Spieler: Er füllt sich mit dem
## Höchsttempo ([MovementRules]) bis höchstens [constant BURST] Sekunden Weg. Zuschläge gibt
## es nicht je Meldung, sonst ließe sich mit vielen Meldungen beliebig weit springen.

## So viele Sekunden Weg lassen sich höchstens ansparen (gebündelte Meldungen).
const BURST := 1.0
## Frühestens so oft gibt es den Zuschlag fürs Ein- und Aussteigen.
const SWITCH_PAUSE := 2.0
## Vorrat nach dem Beitritt: Die Figur steht neben der gespeicherten Stelle.
const JOIN_BUDGET := MovementRules.SLACK + MovementRules.SWITCH_SLACK


## Beim Beitritt: Ab jetzt zählt der Weg von der Stelle des Spielers.
static func join(player: PlayerRecord, time: float) -> void:
	player.budget = JOIN_BUDGET
	player.seen_at = time
	player.switched_at = -SWITCH_PAUSE


## true, wenn der Weg nach [param pos] im Modus [param mode] glaubhaft ist; bucht ihn dann.
static func allow(player: PlayerRecord, pos: Vector2, mode: int, time: float) -> bool:
	var speed := maxf(MovementRules.max_speed(player.mode), MovementRules.max_speed(mode))
	if is_inf(speed):
		player.budget = MovementRules.SLACK
		return true
	var fill := speed * MovementRules.TOLERANCE
	var full := maxf(fill * BURST + MovementRules.SLACK, player.budget)
	var budget := minf(player.budget + fill * maxf(time - player.seen_at, 0.0), full)
	var switching := mode != player.mode and time - player.switched_at >= SWITCH_PAUSE
	if switching:
		budget += MovementRules.SWITCH_SLACK
	var way := player.position.distance_to(pos)
	if way > budget:
		return false
	player.budget = budget - way
	if switching:
		player.switched_at = time
	return true
