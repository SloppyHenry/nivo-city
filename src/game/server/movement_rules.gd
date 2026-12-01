class_name MovementRules
extends RefCounted
## Grobe Plausibilitätsprüfung gemeldeter Bewegungen: Höchsttempo je Modus.
## Der Vogel ist die freie Kamera, keine Figur: Von ihm und zu ihm gilt jede Strecke.

## Zuschlag auf das Höchsttempo (schwankende Bildzeiten).
const TOLERANCE := 1.25
## Spielraum je Meldung in m (Physik-Schritte, Kollisionen).
const SLACK := 1.5
## Zusätzlicher Spielraum beim Ein- und Aussteigen in m.
const SWITCH_SLACK := 10.0


static func is_mode(mode: int) -> bool:
	return PlayerModeSwitch.Mode.values().has(mode)


## Höchsttempo in m/s; im Vogel unbegrenzt.
static func max_speed(mode: int) -> float:
	match mode:
		PlayerModeSwitch.Mode.FUSS:
			return AvatarController.RUN_SPEED
		PlayerModeSwitch.Mode.AUTO:
			return CarPhysics.MAX_SPEED
		_:
			return INF


## Größte glaubhafte Strecke in m nach [param seconds] vom Modus [param from] in [param to].
static func reach(from: int, to: int, seconds: float) -> float:
	var speed := maxf(max_speed(from), max_speed(to))
	if is_inf(speed):
		return INF
	var extra := SWITCH_SLACK if from != to else 0.0
	return speed * maxf(seconds, 0.0) * TOLERANCE + SLACK + extra
