class_name GroupPlanner
extends RefCounted
## Plans who accompanies whom – a pure, testable assignment without nodes.
##
## Leaders lead themselves (-1); companions point to the index
## of their leader. Groups have at most [MAX_GROUP_SIZE] people.

## Probability that a person follows an existing group.
const FOLLOW_CHANCE: float = 0.3
## Maximum group size including the leader.
const MAX_GROUP_SIZE: int = 3
## Sideways offset per companion slot in local space (x to the right of the facing,
## y forward); slots 1 and 2, index 0 is the leader.
const SLOT_OFFSETS: Array[Vector2] = [Vector2(0.8, 0.0), Vector2(-0.8, 0.0)]


## Plans the leader indices for [count] people.
## Entry i is the index of person i's leader, or -1 if i leads
## themselves. Exactly one value per person is drawn from the random source [rng].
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


## Sideways offset of the companion at [slot]; 0 or unknown -> no offset.
static func offset(slot: int) -> Vector2:
	if slot >= 1 and slot <= SLOT_OFFSETS.size():
		return SLOT_OFFSETS[slot - 1]
	return Vector2.ZERO
