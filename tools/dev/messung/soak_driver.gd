extends SceneTree
## Sammelt Monitor-Werte und Konsole-Meldungen über 60 s Fensterlauf.

## Frames bis zum Ende des Laufes (bei 60 fps ca. 60 s).
const SOAK_FRAMES: int = 3600

var _frames: int = 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames % 60 == 0:
		_report("nach %d Frames" % _frames)
	if _frames == SOAK_FRAMES:
		_report("ENDE")
		return true
	return false


## Eine Zeile mit fps, Frame-, Physikzeit, Draw Calls und Objektzahlen.
func _report(label: String) -> void:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var process: float = Performance.get_monitor(Performance.TIME_PROCESS)
	var physics: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims: float = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var objects: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	var nodes: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	print(
		(
			"SOAK %s fps=%.1f process=%.2f ms physics=%.2f ms draws=%.0f prims=%.0f objects=%.0f nodes=%.0f"
			% [label, fps, process * 1000.0, physics * 1000.0, draws, prims, objects, nodes]
		)
	)
