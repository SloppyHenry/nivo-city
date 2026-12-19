extends Node
## Screenshots of the furniture store menu ([FurnitureShopUi]) into `.tmp/shots/`: the catalog
## of the shop way, a chosen piece with stock and amount, and the search.

const OUT_DIR := "res://.tmp/shots"
const STORAGE: Array = [{"teil": "sofa_solide", "farbe": "standard", "anzahl": 2}]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	get_window().size = Vector2i(1280, 720)
	var bg := ColorRect.new()
	bg.color = NeonPalette.NIGHT_SKY
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(bg)
	var ui := FurnitureShopUi.new()
	ui.open(HomeRules.offers("geschaeft"), 2450, STORAGE)
	layer.add_child(ui)
	await _snap("moebelhaus_katalog.png")
	ui.context.item_chosen.emit(FurnitureShopUi.TOOL, "sofa_solide")
	ui.count = 2
	ui.refresh(2450, STORAGE)
	await _snap("moebelhaus_auswahl.png")
	ui.toast("Möbellager: Sofa Solide", true)
	await _snap("moebelhaus_gekauft.png")
	get_tree().quit()


func _snap(file_name: String) -> void:
	for i: int in 12:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT_DIR.path_join(file_name))
