extends "res://tools/dev/ui/ui_e2e.gd"
## G2.10: Berufskleidung, neue Kopfbedeckungen und Clips im Editor (1280×800).
##   godot --path . --audio-driver Dummy --resolution 1280x800 --script tools/dev/abnahme/g2_beruf.gd \
##     -- menue
## Bilder: `.gyro_tmp/shots/g210_*.png`.

const LOOKS: Dictionary = {
	"polizei": {"jacke": "uniformjacke", "kopfbedeckung": "polizeimuetze", "acc": ["handschuhe"]},
	"bau": {"jacke": "warnweste", "kopfbedeckung": "helm", "hose": "overall", "acc": []},
	"richter": {"jacke": "robe", "kopfbedeckung": "keine", "acc": []},
	"feuerwehr": {"jacke": "feuerwehrjacke", "kopfbedeckung": "helm", "acc": ["handschuhe"]},
	"kurier": {"jacke": "sakko", "kopfbedeckung": "sturmhaube", "acc": ["kuriertasche"]},
	"maske": {"jacke": "keine", "kopfbedeckung": "maske", "hose": "overall", "acc": []},
}
const CLIPS: Array[String] = ["fegen", "haende_hoch", "boxen", "gitarre_spielen"]


func _menue() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	await _frames(40)
	await _click_node(_button("Neues Spiel"))
	await _frames(60)
	var editor: Node = current_scene.get_node("NewGameFlow/AvatarEditor")
	var config: AvatarConfig = editor.get("config")
	for look: String in LOOKS:
		var want: Dictionary = LOOKS[look]
		config.parts["jacke"] = want["jacke"]
		config.parts["kopfbedeckung"] = want["kopfbedeckung"]
		config.parts["hose"] = want.get("hose", "hose")
		config.parts["frisur"] = "kurz"
		config.accessories.assign(want["acc"])
		editor.call("_apply", "")
		_check(look + " gültig", AvatarCheck.problem(config.to_dict()).is_empty())
		await _frames(40)
		await _save(look)
	config.parts["frisur"] = "afro"
	config.parts["kopfbedeckung"] = "keine"
	config.height = 1.15
	editor.call("_apply", "")
	await _frames(5)
	for slot: String in AvatarStage.REGIONS:
		editor.call("_select", slot, true)
		await _frames(70)
		await _save("region_" + slot)
	config.height = 1.0
	editor.call("_apply", "")
	var figure: Avatar = editor.call("preview")
	for clip: String in CLIPS:
		figure.player.play(clip)
		await _frames(50)
		await _save("clip_" + clip)
		_check("Clip " + clip, figure.player.current_animation == clip)


func _save(name: String) -> void:
	await _frames(5)
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/g210_%s.png" % name)
