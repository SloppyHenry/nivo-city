extends "res://tests/test_case.gd"
## Loading screen ([WorldLoader]).


## Planning a large city takes one frame of minutes; the screen must not give up over it.
func test_one_long_frame_does_not_use_up_the_wait() -> void:
	assert_true(WorldLoader.waiting(300000) < WorldLoader.SCENE_LIMIT_MS / 100)
	assert_eq(WorldLoader.waiting(16), 16)
