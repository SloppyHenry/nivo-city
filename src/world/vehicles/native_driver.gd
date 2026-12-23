class_name NativeDriver
extends VehicleDriver
## Driver of a car that drives in Rust ([code]TrafficSimNative[/code]): reads all values
## from the state of [VehicleTraffic]. After removal the last state remains.

var _traffic: VehicleTraffic
## Slot in [member VehicleTraffic.vehicles]; -1 after removal.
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


func read_speed() -> float:
	return _v(5)


func read_braking() -> bool:
	return _v(6) > 0.5


func read_ghost() -> bool:
	return _v(8) > 0.5


## Keeps the last state (car was removed, e.g. taken over by the player).
func freeze() -> void:
	var n := _traffic.native_stride
	_frozen = _traffic.native_state.slice(index * n, index * n + n)
	index = -1
