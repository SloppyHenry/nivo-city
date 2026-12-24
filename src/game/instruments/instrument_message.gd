class_name InstrumentMessage
extends RefCounted
## Messages for playing together: what a player does on an organ or a piano, passed on to
## everybody near ([InstrumentDesk]).

## `ablauf`: the held keys over time as text, "0:60,64;85:60;120:" = milliseconds after `zeit`
## and the keys (MIDI) held from then on. `zeit` is the player's own clock.
const NACHT_SPIELEN := "nacht_spielen"
const NACHT_KLANG := "nacht_klang"
const REQUESTS: Array[String] = [NACHT_SPIELEN]
const MAX_TEXT := 600
const MAX_STEPS := 24
const MAX_NOTES := 24
const HIGHEST := 127

const FIELDS: Dictionary = {
	NACHT_SPIELEN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"register": GameMessage.Kind.WHOLE,
		"zeit": GameMessage.Kind.WHOLE,
		"ablauf": GameMessage.Kind.TEXT,
	},
	NACHT_KLANG:
	{
		"spieler_id": GameMessage.Kind.TEXT,
		"wer": GameMessage.Kind.TEXT,
		"haus": GameMessage.Kind.TEXT,
		"platz": GameMessage.Kind.WHOLE,
		"register": GameMessage.Kind.WHOLE,
		"zeit": GameMessage.Kind.WHOLE,
		"ablauf": GameMessage.Kind.TEXT,
	},
}


## [param steps]: [[ms on the own clock, held keys], …], at least one.
static func play(id: int, player: String, stop: int, steps: Array) -> Dictionary:
	var last := steps.slice(-MAX_STEPS)
	var out := {"typ": NACHT_SPIELEN, "anfrage_id": id, "spieler_id": player}
	out.merge({"register": stop, "zeit": int(last[0][0]), "ablauf": encode(last)})
	return out


static func heard(player: String, who: String, seat: Array, msg: Dictionary) -> Dictionary:
	var out := {"typ": NACHT_KLANG, "spieler_id": player, "wer": who}
	out.merge({"haus": seat[0], "platz": seat[1], "register": int(msg["register"])})
	out.merge({"zeit": int(msg["zeit"]), "ablauf": str(msg["ablauf"])})
	return out


static func encode(steps: Array) -> String:
	var out := PackedStringArray()
	for s: Array in steps:
		var notes := PackedStringArray()
		for n: int in (s[1] as PackedInt32Array).slice(0, MAX_NOTES):
			notes.append(str(n))
		out.append("%d:%s" % [int(s[0]) - int(steps[0][0]), ",".join(notes)])
	return ";".join(out)


## [[ms, held keys], …]; [] for anything unreadable.
static func decode(text: String) -> Array:
	var out: Array = []
	if text.length() > MAX_TEXT:
		return out
	for part: String in text.split(";", false):
		var both := part.split(":")
		if both.size() != 2 or not both[0].is_valid_int() or out.size() >= MAX_STEPS:
			return []
		var notes := PackedInt32Array()
		for n: String in both[1].split(",", false):
			if not n.is_valid_int() or int(n) < 0 or int(n) > HIGHEST or notes.size() >= MAX_NOTES:
				return []
			notes.append(int(n))
		out.append([maxi(int(both[0]), 0), notes])
	return out
