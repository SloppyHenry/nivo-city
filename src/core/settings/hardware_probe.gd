class_name HardwareProbe
extends RefCounted
## Picks a graphics preset from the hardware on the very first start (no settings file yet).
## Ultra is never chosen automatically: it stays an explicit choice of the player.

const GB := 1024 * 1024 * 1024


## Applies the matching preset to [param graphics]; without a real renderer nothing changes.
static func apply_first_start(graphics: GraphicsSettings) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var preset := choose(
		RenderingServer.get_video_adapter_type(),
		RenderingServer.get_video_adapter_name(),
		OS.get_processor_count(),
		float(OS.get_memory_info().get("physical", 0)) / GB
	)
	GraphicsPresets.apply(preset, graphics)
	print(
		(
			"HardwareProbe: %s, %d Kerne → Voreinstellung %d"
			% [RenderingServer.get_video_adapter_name(), OS.get_processor_count(), preset]
		)
	)


## Pure decision (testable): adapter type and name, CPU cores, RAM in GB.
static func choose(
	type: RenderingDevice.DeviceType, adapter: String, cores: int, ram_gb: float
) -> SettingsOptions.Preset:
	var name := adapter.to_lower()
	if (
		type == RenderingDevice.DEVICE_TYPE_CPU
		or name.contains("llvmpipe")
		or name.contains("swiftshader")
	):
		return SettingsOptions.Preset.LOW
	if ram_gb > 0.0 and ram_gb < 7.5:
		return SettingsOptions.Preset.LOW
	if name.contains("apple"):
		# Apple Silicon: Pro/Max/Ultra chips have far stronger graphics than the base chip.
		if name.contains("pro") or name.contains("max") or name.contains("ultra"):
			return SettingsOptions.Preset.HIGH
		return SettingsOptions.Preset.MEDIUM
	if type == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		if cores >= 8 and ram_gb >= 15.0:
			return SettingsOptions.Preset.HIGH
		return SettingsOptions.Preset.MEDIUM
	if type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		return SettingsOptions.Preset.LOW
	return SettingsOptions.Preset.MEDIUM
