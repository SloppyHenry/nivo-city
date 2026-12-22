class_name BuildCalm
extends RefCounted
## The map editor stays calm: no play HUD, no weather (unless switched on in "Karte ▾" to
## judge its look) and the frame rate display below the top bar instead of over its buttons.
## Traffic, citizens and parked cars rest ([method rest]).

## "Wetter im Editor" is on: the real weather shows while building too.
static var show_weather := false


## Applies the editor state of [param m]: [param building] true while the editor runs.
static func apply(m: BuildMode, building: bool) -> void:
	var hud := m.get_parent().get_node_or_null(^"Hud") as CanvasLayer
	if hud != null:
		hud.visible = not building
	m.get_tree().call_group(WeatherView.GROUP, &"set_calm", building and not show_weather)
	if not building:
		m.get_tree().set_group(ParkedCars.GROUP, &"visible", true)
		_show_own_car(m, true)
	_dodge_fps.call_deferred(m, building)


## Every frame while building: cars and citizens that appear only now (the city builds them
## some frames after its start, street edits build them anew) rest like the others.
static func rest(m: BuildMode, life: CityLife) -> void:
	for n: Node3D in [life.vehicles, life.citizens]:
		if n != null and n.visible:
			BuildPlayer.set_processing(false, life, [])
	for n: Node in m.get_tree().get_nodes_in_group(ParkedCars.GROUP):
		(n as Node3D).visible = false
	_show_own_car(m, false)


## Toggles the weather in the editor; returns the status text.
static func toggle_weather(m: BuildMode) -> String:
	show_weather = not show_weather
	apply(m, m.mode == BuildSwitch.Mode.BAUEN)
	return "Wetter im Editor an." if show_weather else "Wetter im Editor aus."


static func _show_own_car(m: BuildMode, on: bool) -> void:
	var drive := m.get_parent().get_node_or_null(^"DriveController") as DriveController
	if drive == null:
		return
	for c: Node3D in [drive.car, drive.own]:
		if c != null and c.visible != on:
			c.visible = on


static func _dodge_fps(m: BuildMode, building: bool) -> void:
	if not is_instance_valid(m) or m.dock == null:
		return
	var top := 0.0
	var bar := m.dock.find_child("LeisteOben", true, false) as Control
	if building and bar != null and bar.is_visible_in_tree():
		top = bar.get_global_rect().end.y
	m.get_tree().call_group(FpsOverlay.GROUP, &"dodge", top)
