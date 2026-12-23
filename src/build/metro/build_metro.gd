class_name BuildMetro
extends RefCounted
## Subway tool of the map editor (key L): stations, tracks, exits and lines. The pointer is
## [MetroHand] (stations, tracks) and [MetroPoints] (exits, lines), the picture [MetroShow], the
## map with its undo steps [MetroSession]. Rules and shapes live in Rust.

enum Mode { BAHNHOF, STRECKE, AUFGAENGE, LINIE }

const ID := &"metro"
## Frames computed after the last movement, so that handles settle.
const SETTLE := 14
## The pointer rests this long before a better place is looked for (s), this far away (m).
const REST := 0.25
const LOOK_FAR := 60.0
const NOTE_TIME := 3.0
const TURNS: Array[float] = [PI / 4.0, PI / 24.0]

var m: BuildMode
var bar := MetroBar.new()
var view := MetroView.new()
var session := MetroSession.new()
var hand := MetroHand.new()
var props := MetroProps.new()
var ride := MetroRide.new()
var active := false
var mode: Mode = Mode.BAHNHOF
## Line being edited, 0 = none; -1 = the next station starts a new one.
var line := 0
## Places for stairs of the last picture and the one under the pointer (-1 = none).
var places := PackedFloat64Array()
var hot_exit := -1
## Finding shown last, -1 = none.
var finding := -1
## Message at the pointer and how long it stays (s).
var note := ""
var note_left := 0.0
## Milliseconds of the last computed frame.
var frame_ms := 0.0

var _quiet := 0
var _rest := 0.0
var _looked := false
var _seen: Array = []
var _look := ""
## Another tool wants to see the subway (demolish).
var _wanted := false


func setup(p_m: BuildMode) -> void:
	m = p_m
	session.setup(m)
	view.native = session.native
	view.color_of = session.color_of
	view.wall_of = session.wall_of
	hand.native = session.native
	hand.m = m
	hand.view = view
	hand.done.connect(_on_done)
	hand.said.connect(say)
	hand.picked.connect(select)
	view.visible = false
	m.terrain.view.get_parent().add_child(view)
	view.ticked.connect(_frame)
	session.changed.connect(_on_changed)
	_connect_bar()
	if session.is_ready():
		session.native.call(&"set_magnet", false)
		m.dock.set_tool_bar(ID, bar)
	m.dock.tool_selected.connect(func(id: StringName) -> void: set_active(id == ID))
	m.mode_changed.connect(_on_build_mode)


func _connect_bar() -> void:
	bar.mode_picked.connect(set_mode)
	bar.pressed.connect(func(what: StringName) -> void: MetroChange.button(self, what))
	bar.length_changed.connect(func(v: float) -> void: hand.length = v)
	bar.depth_stepped.connect(func(d: int) -> void: act(&"size", d))
	bar.line_picked.connect(pick_line)
	bar.section.chosen.connect(m.cam.fly_to)
	bar.section.sunk.connect(func(s: float, by: float) -> void: MetroChange.on_sunk(self, s, by))
	bar.section.settled.connect(_on_done.bind("Tiefe"))


## Key L: takes the tool.
func choose() -> void:
	if session.is_ready():
		m.dock.take_tool(ID)


func set_active(on: bool) -> void:
	if not session.is_ready() or on == active:
		return
	active = on
	bar.visible = on
	if on:
		session.touch()
		set_mode(mode)
		return
	hand.cancel()
	hand.hot.clear()
	hand.trouble = {}
	m.houses.label.visible = false
	m.roads.bar.kind_row.auto_underground(false)
	ride.renew(m)


func set_mode(i: int) -> void:
	hand.cancel()
	mode = i as Mode
	hand.mode = i
	hot_exit = -1
	wake()
	bar.show_mode(i)
	m.roads.bar.kind_row.auto_underground(mode == Mode.STRECKE)
	m.dock.hints.refresh()
	m.dock.context.refit()


## The next frames are computed even if nothing moves.
func wake() -> void:
	_quiet = 0


func input(event: InputEvent) -> bool:
	if not active:
		return false
	var mm := event as InputEventMouseMotion
	if mm != null:
		hand.screen = mm.position
		return false
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	hand.screen = mb.position
	session.sync()
	if not mb.pressed:
		hand.release()
	elif mode <= Mode.STRECKE:
		hand.press()
	else:
		MetroPoints.press_mark(self)
	wake()
	return true


## Tool actions of [ToolKeys].
func act(name: StringName, arg: int = 0) -> bool:
	wake()
	var used := false
	match name:
		&"mode":
			used = arg < MetroBar.NAMES.size()
			if used:
				set_mode(arg)
		&"finish":
			used = hand.finish()
		&"back":
			used = hand.back()
		&"cancel":
			used = hand.cancel()
		&"delete":
			used = MetroChange.delete(self)
		&"reroll":
			used = MetroChange.smooth(self)
		&"turn":
			used = MetroChange.turn(self, TURNS[arg])
		&"size":
			used = MetroChange.size(self, arg)
	return used


## Shows [param text] at the pointer and in the bar for a moment.
func say(text: String) -> void:
	note = text
	note_left = NOTE_TIME
	bar.set_status(text)
	wake()


## Opens the properties of station [param id].
func select(id: int) -> void:
	props.show_hall(self, id)


func pick_line(id: int) -> void:
	line = id
	show_lines()
	props.show_line(self, id)


func show_lines() -> void:
	bar.show_lines(session.lines(), line)
	m.dock.context.refit()


## Stores what the native side holds as undo step [param label]; false if nothing changed.
func store(label: String) -> bool:
	wake()
	return session.store(label)


## The demolish tool shows the subway as well.
func show_for_others(on: bool) -> void:
	_wanted = on and session.is_ready()
	wake()


## What lies under street point [param p] as `MetroNative.pick` gives it.
func pick(p: Vector2, reach: float) -> PackedFloat64Array:
	session.sync()
	return session.native.call(&"pick", p, reach)


func remove(what: PackedFloat64Array) -> void:
	session.native.call(&"delete", what)
	hand.hot.clear()
	store("U-Bahn abreißen")


func start_ride(near: Vector2) -> void:
	if not ride.start(m, near):
		say("Für die Testfahrt fehlt ein Bahnhof mit Aufgang")


func _frame(delta: float) -> void:
	if not session.is_ready():
		return
	var below := m.terrain.view.is_underground()
	view.goal = 1.0 if below else 0.0
	view.visible = m.mode == BuildSwitch.Mode.BAUEN and (active or below or _wanted)
	if not view.visible:
		return
	session.sync()
	if not _is_busy(delta):
		return
	var t0 := Time.get_ticks_usec()
	if active and mode <= Mode.STRECKE:
		hand.follow()
		if _rest > REST and not _looked:
			_looked = true
			hand.look_around(LOOK_FAR)
	else:
		if active:
			MetroPoints.find_mark(self)
		hand.look()
	if not hand.state.is_empty():
		MetroShow.show(self)
	frame_ms = float(Time.get_ticks_usec() - t0) / 1000.0


## Whether anything can look different from the last frame.
func _is_busy(delta: float) -> bool:
	var keys := [KEY_SHIFT, KEY_CTRL, KEY_META].map(Input.is_key_pressed)
	var now := [hand.screen, m.cam.global_transform, keys, mode]
	_rest += delta
	if now != _seen:
		_seen = now
		_quiet = 0
		_rest = 0.0
		_looked = false
	if note_left > 0.0:
		note_left -= delta
		if note_left <= 0.0:
			_quiet = 0
	_quiet += 1
	var look := active and mode == Mode.BAHNHOF and not _looked and _rest > REST
	return look or _quiet < SETTLE or view.is_gliding() or bool(hand.state.get("led", false))


func _on_done(label: String) -> void:
	MetroChange.on_done(self, label)


func _on_changed() -> void:
	wake()
	if session.fresh_map:
		ride.stale = true
	if line > 0 and session.line(line).is_empty():
		line = 0
	if line == 0 and not session.lines().is_empty():
		line = int(session.lines()[0]["id"])
	var look := session.look()
	if look != _look:
		_look = look
		view.repaint()
	finding = -1
	show_lines()
	bar.show_findings(session.findings, finding)
	props.refresh(self)


func _on_build_mode(now: BuildSwitch.Mode) -> void:
	hand.cancel()
	if now == BuildSwitch.Mode.SPIELEN:
		ride.renew(m)
		ride.arrive(m.get_parent().get_node("PlayerModeSwitch") as PlayerModeSwitch)
	else:
		session.touch()
		wake()
