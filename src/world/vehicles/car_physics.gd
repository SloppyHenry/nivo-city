class_name CarPhysics
extends RefCounted
## Fahrphysik des Spielerautos (Fahrradmodell, Arcade-Werte).
##
## Reine Logik ohne Nodes: Position und Blickrichtung in der xz-Ebene als
## [Vector2] (x = Welt-x, y = Welt-z). Blickrichtung aus dem Winkel:
## [method forward] liefert [code]Vector2(sin(yaw), cos(yaw))[/code];
## yaw 0 zeigt nach +z, wachsendes yaw dreht nach links.
## [method step] simuliert einen Schritt, [method collide] löst die
## Kollision mit Baugrundstücken und dem Kartenrand.

## Höchsttempo vorwärts und rückwärts (m/s).
const MAX_SPEED: float = 24.0
const MAX_REVERSE: float = 7.0
## Beschleunigung und Bremsverzögerung (m/s²).
const ACCEL: float = 10.0
const BRAKE: float = 16.0
## Auslaufen des Tempos ohne Gas (m/s²).
const FRICTION: float = 3.0
## Radstand des Fahrradmodells (m).
const WHEELBASE: float = 2.6
## Spurweite des Fahrradmodells (m).
const TRACK: float = 1.8
## Maximaler Lenkwinkel (rad) und Annäherungsgeschwindigkeit (rad/s).
const MAX_STEER: float = 0.55
const STEER_SPEED: float = 3.0
## Lenkausschlagverlust je Tempo-Anteil (0..1).
const SPEED_STEER_LOSS: float = 0.6
## Kollisionsradius, Tempo-Verhalten nach Kollision und Umschalt-Schwelle.
const HIT_RADIUS: float = 1.3
const HIT_SPEED_KEEP: float = 0.4
const STAND_SPEED: float = 0.5
## Mindestabstand Zentrum zu Zentrum zweier Autos (m).
const CAR_HIT_DISTANCE: float = 3.4
## Mindestabstand Auto zu Person oder Hund (m).
const PED_HIT_DISTANCE: float = 1.6
## Tempo-Dämpfung nach einer Personen-Kollision (0..1).
const PED_SPEED_KEEP: float = 0.2
## Kleiner Abstand für die Richtungsbestimmung beim Hinausschieben.
const HIT_EPSILON: float = 0.0001

## Position des Autos in der xz-Ebene.
var position: Vector2 = Vector2.ZERO
## Blickrichtung (rad): 0 = +z, wachsend dreht nach links.
var yaw: float = 0.0
## Tempo entlang der Blickrichtung (m/s), negativ = rückwärts.
var speed: float = 0.0
## Aktueller Lenkwinkel (rad), positiv = rechts.
var steer_angle: float = 0.0


## Blickrichtung als Vektor aus dem yaw.
func forward() -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


## Simuliert einen Schritt: throttle -1..1 (positiv = Gas, negativ =
## Bremse/Rückwärts), steer_input -1..1 (positiv = rechts), brake = Vollbremse.
func step(delta: float, throttle: float, steer_input: float, brake: bool) -> void:
	_update_speed(delta, throttle, brake)
	_update_steer(delta, steer_input)
	yaw -= speed / WHEELBASE * tan(steer_angle) * delta
	position += forward() * speed * delta


## Tempo aus Gas, Bremse oder Rückwärts; ohne Gas läuft es aus.
func _update_speed(delta: float, throttle: float, brake: bool) -> void:
	if brake:
		speed = move_toward(speed, 0.0, BRAKE * delta)
		return
	if throttle > 0.0:
		if speed < -STAND_SPEED:
			speed = move_toward(speed, 0.0, BRAKE * delta)
		else:
			speed = minf(MAX_SPEED, speed + ACCEL * throttle * delta)
	elif throttle < 0.0:
		if speed > STAND_SPEED:
			speed = move_toward(speed, 0.0, BRAKE * delta)
		else:
			speed = maxf(-MAX_REVERSE, speed + ACCEL * throttle * delta)
	else:
		speed = move_toward(speed, 0.0, FRICTION * delta)


## Annäherung des Lenkwinkels an die Vorgabe; bei hoher Fahrt weniger
## maximaler Ausschlag (siehe [constant SPEED_STEER_LOSS]).
func _update_steer(delta: float, steer_input: float) -> void:
	var loss: float = SPEED_STEER_LOSS * clampf(absf(speed) / MAX_SPEED, 0.0, 1.0)
	var limit: float = MAX_STEER * (1.0 - loss)
	steer_angle = move_toward(steer_angle, steer_input * limit, STEER_SPEED * delta)


## Schiebt das Auto aus den Baugrundstücken [lots] und vom Kartenrand
## (halbe Kantenlänge [half_extent]) heraus; jede Kollision dämpft das Tempo.
func collide(lots: Array[Rect2], half_extent: float) -> void:
	for r: Rect2 in lots:
		var closest := Vector2(
			clampf(position.x, r.position.x, r.end.x), clampf(position.y, r.position.y, r.end.y)
		)
		var offset: Vector2 = position - closest
		var dist: float = offset.length()
		if dist >= HIT_RADIUS:
			continue
		if dist > HIT_EPSILON:
			position = closest + offset / dist * HIT_RADIUS
		else:
			_push_out_of(r)
		speed *= HIT_SPEED_KEEP
	_limit_bounds(half_extent)


## Wie [method collide], aber gegen die echten Grundrisse in [param walls] (auch gedrehte).
func collide_walls(walls: FootprintGrid, half_extent: float) -> void:
	var out := walls.push_out(position, HIT_RADIUS)
	if out != position:
		position = out
		speed *= HIT_SPEED_KEEP
	_limit_bounds(half_extent)


## Schiebt das Auto aus allen Mittelpunkten [centers] auf [min_distance]
## Abstand hinaus und dämpft das Tempo um den Faktor [keep].
func collide_circles(centers: Array[Vector2], min_distance: float, keep: float) -> void:
	for c: Vector2 in centers:
		var offset: Vector2 = position - c
		var dist: float = offset.length()
		if dist >= min_distance:
			continue
		if dist > HIT_EPSILON:
			position = c + offset / dist * min_distance
		else:
			position -= forward() * min_distance
		speed *= keep


## Kreis-Kollision mit anderen Autos (siehe [constant CAR_HIT_DISTANCE]).
func collide_cars(centers: Array[Vector2]) -> void:
	collide_circles(centers, CAR_HIT_DISTANCE, HIT_SPEED_KEEP)


## Kreis-Kollision mit Bürger:innen und Hunden (siehe [constant PED_HIT_DISTANCE]).
func collide_pedestrians(centers: Array[Vector2]) -> void:
	collide_circles(centers, PED_HIT_DISTANCE, PED_SPEED_KEEP)


## Autmittelpunkt liegt im Rechteck: zur nächstgelegenen Kante hinaus
## und mit [constant HIT_RADIUS] Abstand über sie hinaus schieben.
func _push_out_of(r: Rect2) -> void:
	var dx_min: float = position.x - r.position.x
	var dx_max: float = r.end.x - position.x
	var dy_min: float = position.y - r.position.y
	var dy_max: float = r.end.y - position.y
	var best: float = minf(dx_min, minf(dx_max, minf(dy_min, dy_max)))
	if best == dx_min:
		position.x = r.position.x - HIT_RADIUS
	elif best == dx_max:
		position.x = r.end.x + HIT_RADIUS
	elif best == dy_min:
		position.y = r.position.y - HIT_RADIUS
	else:
		position.y = r.end.y + HIT_RADIUS


## Position auf ±(half_extent − HIT_RADIUS) begrenzen; eine echte
## Begrenzung dämpft ebenfalls das Tempo.
func _limit_bounds(half_extent: float) -> void:
	var limit: float = half_extent - HIT_RADIUS
	var before: Vector2 = position
	position.x = clampf(position.x, -limit, limit)
	position.y = clampf(position.y, -limit, limit)
	if position != before:
		speed *= HIT_SPEED_KEEP


## Setzt Position und Winkel und ruhende Fahrwerte.
func place(p_position: Vector2, p_yaw: float) -> void:
	position = p_position
	yaw = p_yaw
	speed = 0.0
	steer_angle = 0.0
