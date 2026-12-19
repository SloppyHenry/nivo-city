## Global class by name, loaded at run time. A compile-time reference from a --script test
## would compile the map code before the autoloads (Settings) exist.

static func of(n: String) -> Variant:
	for c: Dictionary in ProjectSettings.get_global_class_list():
		if c["class"] == n:
			return load(c["path"])
	return null
