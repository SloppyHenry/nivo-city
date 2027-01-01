extends "res://tests/test_case.gd"
## Near stages of the buildings only around the camera ([NearStages]).

const KEY := "altstadt/eckhaus_63"
const BATCH := KEY + "@0,0"
const LABEL := "altstadt_eckhaus_63_0_0"

var _city: Node3D
var _lod: LodSwitch
var _stages: NearStages
var _xfs: Array[Transform3D] = []


func before_each() -> void:
	SnowCapQueue.on_demand = true  # no snow caps: quitting in the middle of one can crash
	SnowCapQueue.wanted = false
	_city = Node3D.new()
	_lod = LodSwitch.new()
	_city.add_child(_lod)
	_stages = NearStages.create(_city, _lod)
	_lod.stages = _stages
	_xfs = [Transform3D(Basis.IDENTITY, Vector3(50, 0, 50))]
	BuildingBatch.add(_city, _lod, BATCH, _xfs, false, _stages)
	BuildingBatch.add(_city, _lod, BATCH, _xfs, true, _stages)


func after_each() -> void:
	_city.free()
	SnowCapQueue.on_demand = false
	SnowCapQueue.wanted = true


## The camera stands at [param eye] until the models around it are loaded.
func _look(eye: Vector3) -> void:
	_lod.update(eye)
	for _i: int in 500:
		if _stages.pending() == 0:
			return
		OS.delay_msec(2)
		_lod.update(eye)


func _part(suffix: String = "") -> MultiMeshInstance3D:
	return _city.get_node_or_null(LABEL + suffix) as MultiMeshInstance3D


func test_near_comes_and_goes_and_one_half_always_shows() -> void:
	var limit := BuildingAssets.fern_ab(KEY)
	var seen: Array[bool] = []
	for d: float in [900.0, limit + 160.0, limit + 90.0, limit - 40.0, 0.0, limit + 60.0, 900.0]:
		_look(Vector3(50.0 + d, 0.0, 50.0))
		var near := _part()
		seen.append(near != null)
		var mid := _part(BuildingBatch.MITTE)
		var close := (near != null and near.visible) or (mid != null and mid.visible)
		assert_true(close != _part(BuildingBatch.FERN).visible, "exactly one half at %.0f m" % d)
	assert_eq(seen, [false, false, true, true, true, true, false] as Array[bool])
	assert_true(_part(BuildingBatch.SCHATTEN) != null, "the shadow copy stays")


func test_the_ends_of_a_very_long_model_are_near() -> void:
	var key := "koeln_wahrzeichen/rheinseilbahn"
	var batch := key + "@-1,-1"
	var at: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(-28, 0, -480))]
	BuildingBatch.add(_city, _lod, batch, at, false, _stages)
	BuildingBatch.add(_city, _lod, batch, at, true, _stages)
	_look(Vector3(397, 7, -517))  # in front of the station, 430 m from the middle
	var label := BuildingBatch.label_of(batch)
	assert_true(_city.has_node(label), "near stage stands")
	assert_false(
		(_city.get_node(label + BuildingBatch.FERN) as Node3D).visible, "coarse half hidden"
	)


func test_a_locked_city_has_no_near_stages() -> void:
	_look(Vector3(50, 0, 50))
	assert_true(_part() != null)
	_lod.lock_far(true)
	_stages.update(Vector3.INF)
	assert_true(_part() == null, "no near stage")
	assert_true(_part(BuildingBatch.FERN).visible)


func test_a_house_switched_off_stays_off_and_comes_back() -> void:
	var shell := InteriorCityShell.lazy(_city, KEY, _xfs[0])
	shell.set_shown(false)
	_look(Vector3(50, 0, 50))
	var mm := _part().multimesh
	assert_eq(mm.get_meta(InteriorCityShell.META_OFF, {}), {0: true})
	shell.set_shown(true)
	assert_eq(mm.get_meta(InteriorCityShell.META_OFF, {}), {})


func test_a_stack_removed_in_build_mode_is_forgotten() -> void:
	_stages.forget(BATCH)
	_look(Vector3(50, 0, 50))
	assert_true(_part() == null, "no near stage")
