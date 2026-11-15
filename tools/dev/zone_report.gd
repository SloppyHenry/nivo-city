extends SceneTree
## Reporter: gibt die Urspruende der Chunks einer Zone aus (fuer cam_driver).

const DEFAULT_CONFIG: String = "res://resources/config/city_config_default.tres"


func _initialize() -> void:
	var config := load(DEFAULT_CONFIG) as CityConfig
	var zone_rng := RandomNumberGenerator.new()
	zone_rng.seed = config.seed
	var map := ZonePlanner.plan(config, zone_rng)
	var wanted := int(ZoneMap.Zone.PARK)
	if OS.get_cmdline_user_args().size() > 0:
		var names := {"DOWNTOWN": 0, "SUBURB": 1, "INDUSTRY": 2, "PARK": 3, "WATER": 4, "RURAL": 5}
		wanted = int(names.get(OS.get_cmdline_user_args()[0].to_upper(), wanted))
	for chunk: ZoneChunk in ZoneChunk.build_groups(map, 2):
		if chunk.zone == wanted:
			prints("origin %.1f %.1f", chunk.origin.x, chunk.origin.y)
	quit()
