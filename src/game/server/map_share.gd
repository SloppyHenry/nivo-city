class_name MapShare
extends RefCounted
## Die `karte.json` des Servers zum Herunterladen: einmal gelesen, gepackt und in Stücke
## geteilt. Mehr braucht eine Karte im Spiel nicht.

## Bytes je Stück; als Base64 passt es in eine Nachricht.
const PART_BYTES := 45 * 1024

var size: int = 0
var checksum: String = ""
var _packed := PackedByteArray()


## null, wenn es im Ordner [param dir] keine brauchbare Karte gibt.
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


## Die Antwort auf `karte_holen`; {} wenn es das Stück nicht gibt.
func reply(request: Dictionary) -> Dictionary:
	var index := int(request["ab"])
	if index < 0 or index >= parts():
		return {}
	var data := _packed.slice(index * PART_BYTES, (index + 1) * PART_BYTES)
	return MapMessage.part(request, parts(), size, checksum, Marshalls.raw_to_base64(data))
