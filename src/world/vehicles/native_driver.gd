class_name NativeDriver
extends VehicleDriver
## Fahrer eines Autos, das in Rust fährt ([code]TrafficSimNative[/code]): liest Lage, Blick
## und Höhe aus dem Zustand von [VehicleTraffic]. Nach dem Entfernen bleibt der letzte Stand.

var _traffic: VehicleTraffic
## Platz in [member VehicleTraffic.vehicles]; -1 nach dem Entfernen.
var index: int = -1
var _frozen := PackedFloat32Array()


func _init(p_traffic: VehicleTraffic, p_index: int) -> void:
	_traffic = p_traffic
	index = p_index


func _v(k: int) -> float:
	if index < 0:
		return _frozen[k]
	return _traffic.native_state[index * _traffic.native_stride + k]


func position() -> Vector2:
	return Vector2(_v(0), _v(2))


func height() -> float:
	return _v(1)


func heading() -> Vector2:
	return Vector2(_v(3), _v(4))


## Behält den letzten Stand (Auto wurde entfernt, z. B. vom Spieler übernommen).
func freeze() -> void:
	var n := _traffic.native_stride
	_frozen = _traffic.native_state.slice(index * n, index * n + n)
	index = -1
