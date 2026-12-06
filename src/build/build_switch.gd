class_name BuildSwitch
extends RefCounted
## Rules for switching build ↔ play (pure, testable): which mode follows after the
## toggle key and what runs in which mode. [BuildMode] carries them out.

enum Mode { BAUEN, SPIELEN }


## Mode after pressing the toggle key.
static func toggled(mode: Mode) -> Mode:
	return Mode.SPIELEN if mode == Mode.BAUEN else Mode.BAUEN


## Do citizens, traffic, driving controls and bird's-eye camera run in this mode?
static func play_runs(mode: Mode) -> bool:
	return mode == Mode.SPIELEN


## Are build camera, dock, plan, overlay and far stage active in this mode?
static func build_ui(mode: Mode) -> bool:
	return mode == Mode.BAUEN
