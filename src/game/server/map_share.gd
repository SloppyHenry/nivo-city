class_name MapShare
extends RefCounted
## The server's `karte.json` for download: read once, packed and split into chunks.
## A map in the game doesn't need more.

## Bytes per chunk; as Base64 it fits into one message.
const PART_BYTES := 45 * 1024

var size: int = 0
var checksum: String = ""
var _packed := PackedByteArray()


## null if folder [param dir] has no usable map.
static func load_dir(dir: String) -> MapShare:
	var raw := FileAccess.get_file_as_bytes(dir.path_join(MapData.FILE))
	if raw.is_empty() or raw.size() > MapData.MAX_BYTES:
		return null
	var out := MapShare.new()
	out.size = raw.size()
	out.checksum = SaveGame.map_checksum(dir)
	out._packed = raw.compress(FileAccess.COMPRESSION_GZIP)
	return out


func parts() -> int:
	return ceili(float(_packed.size()) / PART_BYTES)


## The response to `karte_holen`; {} if the chunk doesn't exist.
func reply(request: Dictionary) -> Dictionary:
	var index := int(request["ab"])
	if index < 0 or index >= parts():
		return {}
	var data := _packed.slice(index * PART_BYTES, (index + 1) * PART_BYTES)
	return MapMessage.part(request, parts(), size, checksum, Marshalls.raw_to_base64(data))
