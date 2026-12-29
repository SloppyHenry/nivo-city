extends "res://tests/test_case.gd"
## Requests for snow caps that wait for the first flakes ([SnowCapQueue]).


func test_a_mesh_that_goes_is_not_kept_by_its_request() -> void:
	var demand := SnowCapQueue.on_demand
	var wanted := SnowCapQueue.wanted
	SnowCapQueue.on_demand = true
	SnowCapQueue.wanted = false
	var gone := ArrayMesh.new()
	var stays := ArrayMesh.new()
	var asked := func(_caps: ArrayMesh) -> void: pass
	SnowCapQueue.request(gone, asked)
	SnowCapQueue.request(stays, asked)
	var before := SnowCapQueue._later.size()
	SnowCapQueue.forget_mesh(gone)
	assert_eq(SnowCapQueue._later.size(), before - 1, "only the request of that mesh goes")
	var ref: WeakRef = weakref(gone)
	gone = null
	assert_true(ref.get_ref() == null, "nothing holds the mesh any more")
	SnowCapQueue.forget_mesh(stays)
	SnowCapQueue.on_demand = demand
	SnowCapQueue.wanted = wanted
