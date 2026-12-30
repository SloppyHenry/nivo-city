extends "res://tests/test_case.gd"
## Picture in the windows of the own apartment ([HomeWindow]): only drawn while one looks.


func test_panes_behind_the_camera_are_not_seen() -> void:
	var view := Projection.create_perspective(75.0, 1.0, 0.1, 100.0)
	var planes: Array[Plane] = []
	for side: int in 6:
		planes.append(view.get_projection_plane(side))
	var pane := AABB(Vector3(-1, -1, 0), Vector3(2, 2, 0.01))
	assert_true(HomeWindow.in_frustum(Transform3D(Basis(), Vector3(0, 0, -5)) * pane, planes))
	assert_false(HomeWindow.in_frustum(Transform3D(Basis(), Vector3(0, 0, 5)) * pane, planes))
	assert_false(HomeWindow.in_frustum(Transform3D(Basis(), Vector3(40, 0, -5)) * pane, planes))
	assert_true(HomeWindow.in_frustum(AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0), planes))
