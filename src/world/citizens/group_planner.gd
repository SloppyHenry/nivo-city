class_name GroupPlanner
extends RefCounted
## Plant, wer wessen Begleitung ist – reine, testbare Zuordnung ohne Nodes.
##
## Anführer:innen führen sich selbst (-1); Begleitungen zeigen auf den Index
## ihrer Anführer:in. Gruppen umfassen höchstens [MAX_GROUP_SIZE] Personen.

## Wahrscheinlichkeit, dass eine Person einer bestehenden Gruppe folgt.
const FOLLOW_CHANCE: float = 0.3
## Maximale Gruppengröße inklusive der Anführer:in.
const MAX_GROUP_SIZE: int = 3
## Seitlicher Versatz je Begleitungs-Slot im lokalen Raum (x rechts vom Blick,
## y nach vorn); Slot 1 und 2, Index 0 ist die Anführer:in.
const SLOT_OFFSETS: Array[Vector2] = [Vector2(0.8, 0.0), Vector2(-0.8, 0.0)]


## Plant für [count] Personen die Anführer-Indizes.
## Eintrag i ist der Index der Anführer:in von Person i, oder -1 wenn i selbst
## führt. Aus dem Zufall [rng] wird genau ein Wert je Person gezogen.
static func plan(count: int, rng: RandomNumberGenerator) -> Array[int]:
	var result: Array[int] = []
	var last_leader: int = 0
	var members: int = 1
	for i: int in count:
		if i > 0 and members < MAX_GROUP_SIZE and rng.randf() < FOLLOW_CHANCE:
			result.append(last_leader)
			members += 1
		else:
			result.append(-1)
			last_leader = i
			members = 1
	return result


## Seitlicher Versatz der Begleitung am [slot]; 0 oder unbekannt -> kein Versatz.
static func offset(slot: int) -> Vector2:
	if slot >= 1 and slot <= SLOT_OFFSETS.size():
		return SLOT_OFFSETS[slot - 1]
	return Vector2.ZERO
