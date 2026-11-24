class_name MapAutosave
extends Node
## Autosave im Bau-Modus (B6-B): alle [constant INTERVAL] s, beim Wechsel zum Spielen
## und beim Beenden. Der Schnappschuss entsteht im Haupt-Thread, das Schreiben läuft
## in einer Hintergrundaufgabe und überschreibt nie die Haupt-`karte.json`.

## Ein Schreiblauf ist fertig (Ergebnis für Statusmeldungen).
signal written(ok: bool)

const INTERVAL := 120.0
## Unterordner mit der Sicherung einer benannten Karte.
const BACKUP_DIR := "autosave"
## Kennung einer Sicherung ohne eigene Karte.
const TEMP_PREFIX := "_autosave_"

var session: MapSession
## Dauer des letzten Schnappschusses in ms (Haupt-Thread).
var last_snapshot_ms := 0.0
## Dauer des letzten Schreibens in ms (Hintergrund).
var last_write_ms := 0.0

var _elapsed := 0.0
var _task := -1
var _last_ok := false


func _process(delta: float) -> void:
	tick(delta)


## Zeitgeber fortschreiben (vom Bau-Modus oder in Tests aufgerufen).
func tick(delta: float) -> void:
	_poll()
	if session == null or not session.dirty:
		return
	_elapsed += delta
	if _elapsed >= INTERVAL:
		_elapsed = 0.0
		save()


## Schnappschuss erstellen und das Schreiben starten; false bei leerem Text oder
## laufender Aufgabe. Zeitpunkte werden nie gehäuft.
func save() -> bool:
	if session == null or session.map == null or not session.dirty:
		return false
	if _task >= 0:
		return false
	var t0 := Time.get_ticks_usec()
	# Nur die Kopie der Daten im Haupt-Thread (≈ 0,5 ms); Text und Schreiben im Hintergrund.
	var snap: Dictionary = MapCodec.to_dict(session.map).duplicate(true)
	last_snapshot_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_task = WorkerThreadPool.add_task(_write.bind(snap, target_dir()))
	return true


## Hintergrundaufgabe abschließen und das Ergebnis im Haupt-Thread melden.
func _poll() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	written.emit(_last_ok)


## Beim Beenden genau einmal auf eine offene Aufgabe warten.
func shutdown() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


## Zielordner: Sicherung unter der Karte, sonst eine eigene Kennung.
func target_dir() -> String:
	if session == null:
		return ""
	if not session.map_id.is_empty():
		return MapLibrary.user_dir(session.map_id).path_join(BACKUP_DIR)
	var safe := MapLibrary.make_id(session.display_name())
	return MapStore.USER_ROOT.path_join(TEMP_PREFIX + safe)


func _write(snap: Dictionary, dir: String) -> void:
	var t0 := Time.get_ticks_usec()
	_last_ok = MapStore.save_text(JSON.stringify(snap, "\t", false), dir)
	last_write_ms = float(Time.get_ticks_usec() - t0) / 1000.0
