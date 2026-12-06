class_name TrafficTiming
extends Resource
## Signal timings of a junction (all values in seconds).
##
## The times apply per axis; a full cycle consists of two halves
## (NS period and EW period), see [member cycle_length].

## Number of cycle halves (NS and EW period).
const HALVES: float = 2.0

## Duration of the green phase in seconds.
@export var green: float = 12.0
## Duration of the yellow phase in seconds.
@export var yellow: float = 2.5
## All-red clearance time before the next green phase (seconds).
@export var all_red: float = 2.0
## The last seconds of the pedestrian green phase blink.
@export var pedestrian_flash: float = 4.0
## Blink frequency of the pedestrian signal in Hz.
@export var flash_rate: float = 3.0


## Total duration of a cycle: 2 · (green + yellow + all-red).
func cycle_length() -> float:
	return HALVES * (green + yellow + all_red)
