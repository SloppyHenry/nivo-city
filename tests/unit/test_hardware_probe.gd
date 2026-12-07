extends "res://tests/test_case.gd"
## Preset choice on the first start from the hardware.

const P := SettingsOptions.Preset

var cpu := RenderingDevice.DEVICE_TYPE_CPU
var integrated := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
var discrete := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU


func test_software_renderer_is_low() -> void:
	assert_eq(HardwareProbe.choose(cpu, "llvmpipe", 16, 32.0), P.LOW)


func test_small_ram_is_low() -> void:
	assert_eq(HardwareProbe.choose(discrete, "GeForce", 8, 4.0), P.LOW)


func test_intel_integrated_is_low() -> void:
	assert_eq(HardwareProbe.choose(integrated, "Intel UHD 620", 4, 8.0), P.LOW)


func test_apple_base_chip_is_medium() -> void:
	assert_eq(HardwareProbe.choose(integrated, "Apple M2", 8, 16.0), P.MEDIUM)


func test_apple_pro_chip_is_high() -> void:
	assert_eq(HardwareProbe.choose(integrated, "Apple M3 Pro", 12, 18.0), P.HIGH)


func test_strong_discrete_is_high_never_ultra() -> void:
	assert_eq(HardwareProbe.choose(discrete, "RTX 4090", 24, 64.0), P.HIGH)


func test_weak_discrete_is_medium() -> void:
	assert_eq(HardwareProbe.choose(discrete, "GTX 1050", 4, 8.0), P.MEDIUM)
