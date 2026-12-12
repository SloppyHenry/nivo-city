class_name AssetLanguage
extends RefCounted
## Resolves and filters multilingual lettering meshes inside building GLBs.
##
## bpipe exports each building GLB with root extra `"sprachen": '["de", "en"]'`,
## neutral text meshes (`<name>_schrift`, no language extra, always kept) and
## per-language meshes (`<name>_schrift_<lang>`) carrying glTF extras
## `{"teil": "schrift", "sprache": "<lang>"}`.

const ROOT_LANGS: StringName = &"sprachen"
const EXTRA_PART: String = "teil"
const PART_TEXT: String = "schrift"
const EXTRA_LANG: String = "sprache"


## Active language code from the Settings autoload, or default in headless/tests.
static func active() -> String:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var node: Node = (loop as SceneTree).root.get_node_or_null(^"Settings")
		if node != null:
			var data: SettingsData = node.get(&"data") as SettingsData
			if data != null:
				return data.display.language
	return SettingsOptions.DEFAULT_LANGUAGE


## Languages listed in the GLB root extra `"sprachen"`; empty if none.
static func supported(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if root == null:
		return out
	var all_extras: Dictionary = GlbMeta.extras(root)
	if not all_extras.has(ROOT_LANGS):
		return out
	var raw: Variant = GlbMeta.json_extra(root, ROOT_LANGS)
	if raw is Array:
		for entry: Variant in raw as Array:
			var code: String = str(entry)
			if not code.is_empty():
				out.append(code)
	return out


## Language to use for [param root]: [param requested] (or active setting) if present,
## otherwise default language or the first language listed on the GLB.
static func resolve(root: Node, requested: String = "") -> String:
	var wanted: String = requested if not requested.is_empty() else active()
	var available: PackedStringArray = supported(root)
	if available.is_empty() or available.has(wanted):
		return wanted
	if available.has(SettingsOptions.DEFAULT_LANGUAGE):
		return SettingsOptions.DEFAULT_LANGUAGE
	return available[0]


## True if [param mi] (or an ancestor up to [param root]) is a language-specific
## lettering mesh whose language does not match [param active_lang].
static func is_other_language(mi: Node3D, root: Node, active_lang: String) -> bool:
	var node: Node = mi
	while node != null and node != root:
		if node.has_meta(&"extras"):
			var extras: Variant = node.get_meta(&"extras")
			if extras is Dictionary:
				var dict: Dictionary = extras as Dictionary
				if str(dict.get(EXTRA_PART, "")) == PART_TEXT and dict.has(EXTRA_LANG):
					var lang: String = str(dict.get(EXTRA_LANG, ""))
					return not lang.is_empty() and lang != active_lang
		node = node.get_parent()
	return false
