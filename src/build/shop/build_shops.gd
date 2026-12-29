class_name BuildShops
extends RefCounted
## Connects the shop window ([ShopPanel]) with the map editor: a click on a shop opens it, and
## "Laden einrichten" in the house bar sets up the shops placed next.


static func setup(dock: BuildDock, houses: BuildHouses) -> void:
	var panel := ShopPanel.new()
	dock.shop = panel
	dock.add_child(panel)
	dock.context.set_head(&"house", HouseCardHead.new())
	houses.sync.applied.connect(panel.refresh)
	houses.bar.shop_pressed.connect(func() -> void: _open_model(dock, houses))
	houses.bar.config_changed.connect(func(_cfg: Dictionary) -> void: _model_changed(dock, houses))
	panel.edit.changed.connect(
		func() -> void:
			if panel.edit.house == null:
				houses.house.shop = panel.edit.changes
	)
	panel.house_wanted.connect(
		func(key: String) -> void:
			dock.take_tool(&"house")
			houses.bar.select_key(key)
			dock.context.mark(key)
	)


static func _open_model(dock: BuildDock, houses: BuildHouses) -> void:
	if dock.shop.visible:
		dock.shop.shut()
	elif HouseKind.is_shop(houses.house.key):
		dock.props.close()
		dock.shop.open_model(houses.house.key, houses.house.shop)


## Another model has another standard: the set-up of the last one does not carry over.
static func _model_changed(dock: BuildDock, houses: BuildHouses) -> void:
	var panel := dock.shop
	var key := houses.house.key
	houses.bar.offer_shop(HouseKind.is_shop(key) and not houses.house.swap_mode)
	if houses.house.shop_key == key:
		return
	houses.house.shop_key = key
	houses.house.shop = {}
	if panel.visible and panel.edit.house == null:
		if HouseKind.is_shop(key):
			panel.open_model(key, {})
		else:
			panel.shut()
