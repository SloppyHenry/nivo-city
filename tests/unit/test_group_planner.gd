extends "res://tests/test_case.gd"
## Tests for GroupPlanner: assignment of leaders and companions.

## Count for the companion share test.
const COUNT_SHARE: int = 1000
## Count for the group limit test.
const COUNT_LIMIT: int = 200
## Lower and upper bound of the companion share.
const SHARE_MIN: float = 0.15
const SHARE_MAX: float = 0.4
## Seeds for limit, share and determinism.
const SEED_LIMIT: int = 3
const SEED_SHARE: int = 5
const SEED_DUP: int = 11
## Seed for the order test.
const SEED_ORDER: int = 2
## Maximum companions per leader.
const MAX_FOLLOWERS: int = GroupPlanner.MAX_GROUP_SIZE - 1
## Expected magnitude of the slot offset.
const OFFSET_LEN: float = 0.8


## Random generator with a fixed seed.
func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## Number of entries pointing to a leader (companions).
func _followers(result: Array[int]) -> int:
	var count: int = 0
	for entry: int in result:
		if entry >= 0:
			count += 1
	return count


## The plan has exactly count entries and person 0 leads themself.
func test_plan_size_and_first_leads() -> void:
	var result: Array[int] = GroupPlanner.plan(60, _rng(1))
	assert_eq(result.size(), 60, "Länge 60")
	assert_eq(result[0], -1, "Person 0 führt sich selbst")


## No leader has more than MAX_FOLLOWERS companions (seed 3, 200 people).
func test_group_size_limit() -> void:
	var result: Array[int] = GroupPlanner.plan(COUNT_LIMIT, _rng(SEED_LIMIT))
	var per_leader: Array[int] = []
	per_leader.resize(COUNT_LIMIT)
	per_leader.fill(0)
	for i: int in result.size():
		if result[i] >= 0:
			per_leader[result[i]] += 1
	for leader_idx: int in COUNT_LIMIT:
		assert_true(per_leader[leader_idx] <= MAX_FOLLOWERS, "Gruppe höchstens MAX_GROUP_SIZE groß")


## Every companion entry points to a person with a smaller index.
func test_leader_precedes_follower() -> void:
	var result: Array[int] = GroupPlanner.plan(COUNT_LIMIT, _rng(SEED_ORDER))
	for i: int in result.size():
		if result[i] >= 0:
			assert_true(result[i] < i, "Anführer:in hat kleineren Index")


## The companion share with seed 5 and 1000 people lies in the expected range.
func test_follow_share() -> void:
	var result: Array[int] = GroupPlanner.plan(COUNT_SHARE, _rng(SEED_SHARE))
	var share: float = float(_followers(result)) / float(COUNT_SHARE)
	assert_true(share >= SHARE_MIN and share <= SHARE_MAX, "Anteil zwischen 0.15 und 0.4")


## Gleicher Seed erzeugt ex denselben Plan.
func test_deterministic() -> void:
	var a: Array[int] = GroupPlanner.plan(100, _rng(SEED_DUP))
	var b: Array[int] = GroupPlanner.plan(100, _rng(SEED_DUP))
	assert_eq(a, b, "zwei gleiche Seeds erzeugen gleichen Plan")


## Slot 1 and 2 are different and have the magnitude OFFSET_LEN.
func test_offsets_differ() -> void:
	var o1: Vector2 = GroupPlanner.offset(1)
	var o2: Vector2 = GroupPlanner.offset(2)
	assert_true(o1 != o2, "Slot 1 und 2 unterscheiden sich")
	assert_almost_eq(o1.length(), OFFSET_LEN, 0.0001, "Betrag von Slot 1")
	assert_almost_eq(o2.length(), OFFSET_LEN, 0.0001, "Betrag von Slot 2")

## Summary: checked are length, self-leading, group limit,
## order, share, determinism and slot offsets.
