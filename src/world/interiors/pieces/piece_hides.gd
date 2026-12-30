class_name PieceHides
extends Resource
## What large pieces of furniture hide ([PieceOccluder]): triangle corners per piece, for all of
## them in one file. Written by `tools/dev/innenraum/moebel_backen.gd`, so that no mesh has to
## be read back while playing. A piece made anew since then hides nothing until the next run.

const FILE := "res://resources/interiors/piece_hides.res"

static var _table: PieceHides = null

@export var corners: Dictionary[String, PackedVector3Array] = {}
## [member InteriorPiece.source] of the piece the corners were made from.
@export var sources: Dictionary[String, String] = {}


static func table() -> PieceHides:
	if _table == null:
		_table = load(FILE) as PieceHides if ResourceLoader.exists(FILE) else PieceHides.new()
	return _table


## Corners for piece [param part], empty if it hides nothing.
func of(part: String, piece: InteriorPiece) -> PackedVector3Array:
	if sources.get(part, "") != piece.source:
		return PackedVector3Array()
	return corners[part]


## Takes over what [param piece] hides now; whether that is anything.
func renew(part: String, piece: InteriorPiece) -> bool:
	var now := PieceOccluder.corners(piece)
	if now.is_empty():
		corners.erase(part)
		sources.erase(part)
		return false
	corners[part] = now
	sources[part] = piece.source
	return true
