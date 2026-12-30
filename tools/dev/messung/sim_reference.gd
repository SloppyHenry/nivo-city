extends SceneTree
## Schreibt den Referenzlauf der Stadtsimulation ([TestSimTrace]) nach
## tests/data/sim_reference.json. Nur neu erzeugen, wenn sich das Verhalten absichtlich ändert.
## Aufruf: godot --headless --path . -s res://tools/dev/messung/sim_reference.gd
## Mit leerem Benutzerordner aufrufen wie tools/check.sh (Mac: HOME, Linux: XDG_DATA_HOME auf
## einen neuen Ordner), sonst zählen die eigenen Spieleinstellungen (Zahl der Autos) mit.


func _process(_delta: float) -> bool:
	var t0 := Time.get_ticks_msec()
	# Erst zur Laufzeit laden (wie tests/test_runner.gd), sonst fehlen die Autoloads.
	var trace: GDScript = load("res://tests/helpers/sim_trace.gd")
	var data: Array = trace.call("record", root)
	var f := FileAccess.open(trace.call("path"), FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("SIMREF Stichproben=%d ms=%d" % [data.size(), Time.get_ticks_msec() - t0])
	quit()
	return true
