class_name MapLiveLog
extends RefCounted
## What the AI did through the live connection and what the player allows: the list for the
## panel, pause and stop, and the map as it was before the first change. Pure, no nodes.

signal changed

## The map server says hello every 4 s; without a word for this long it counts as gone.
const ALIVE_MS := 12000
const MAX_ENTRIES := 40
const NAME_LENGTH := 40

var paused := false
var stopped := false
## Name the AI client gave itself; only ever shown as text.
var client := ""
## Oldest first: {"tool", "text", "detail", "n" (changes)}.
var entries: Array[Dictionary] = []
## Changes since switching on (or since the last take-back).
var steps := 0
## [MapState] before the first of them; empty without one.
var before := {}
## The player changed the map in between.
var mixed := false

var _heard := -ALIVE_MS
## Fingerprint of the map after the last change of the AI.
var _last := 0


## Notes a request; [param now] in ms.
func heard(rq: Dictionary, now: int) -> void:
	_heard = now
	client = clean(str(rq.get("client", "")))
	var tool := clean(str(rq.get("tool", "")))
	if not tool.is_empty():
		_entry(tool)


## Text from outside for the display: short, one line, no control characters.
static func clean(text: String) -> String:
	return text.strip_escapes().strip_edges().left(NAME_LENGTH)


func connected(now: int) -> bool:
	return now - _heard < ALIVE_MS


## Why the AI may not change anything ("" = it may).
func gate() -> String:
	if stopped:
		return "stopped"
	return "paused" if paused else ""


## A change went through: [param was] is the state before it, [param rev_old] and
## [param rev_new] the fingerprints around it.
func took(tool: String, detail: String, was: Dictionary, rev_old: int, rev_new: int) -> void:
	if before.is_empty():
		before = was
	elif rev_old != _last:
		mixed = true
	_last = rev_new
	steps += 1
	var e := _entry(clean(tool))
	e["n"] = int(e["n"]) + 1
	e["detail"] = detail
	changed.emit()


## True if the player changed the map since the first change of the AI ([param rev]: now).
func has_own_edits(rev: int) -> bool:
	return mixed or (steps > 0 and rev != _last)


func set_paused(on: bool) -> void:
	paused = on
	stopped = false
	changed.emit()


func stop() -> void:
	stopped = true
	paused = false
	changed.emit()


## Everything was taken back: the next change starts anew.
func reset() -> void:
	steps = 0
	before = {}
	mixed = false
	entries.clear()
	changed.emit()


func _entry(tool: String) -> Dictionary:
	if entries.is_empty() or str(entries[-1]["tool"]) != tool:
		entries.append({"tool": tool, "text": MapLiveWords.of(tool), "detail": "", "n": 0})
		if entries.size() > MAX_ENTRIES:
			entries.pop_front()
		changed.emit()
	return entries[-1]
