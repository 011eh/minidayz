extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/items/items_gallery.png"

var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT.get_base_dir())
	root.size = Vector2i(1680, 900)
	var row := HBoxContainer.new()
	root.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scene: PackedScene = load("res://dev_res/item_gallery/item_gallery.tscn")
	for tab_name in ["Melee Weapon", "Gear"]:
		var gallery: Control = scene.instantiate()
		gallery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(gallery)
		var tabs: TabContainer = gallery.get_node("TabContainer")
		tabs.current_tab = tabs.get_node(tab_name).get_index()
		if tab_name == "Melee Weapon":
			var container: Node = tabs.get_node(tab_name)
			var ids: Array = ItemTestCatalog.table(&"melee").keys()
			ids.sort()
			var index := ids.find(ItemTestIds.PROJECT_PAN)
			container.get_node("ItemList").select(index)
			container.show_item_info(index)
	for frame in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var save_error := root.get_texture().get_image().save_png(OUTPUT)
	var errors := 0 if save_error == OK else 1
	row.free()
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			print("ERROR " + event.message)
			errors += 1
	print("SNAPSHOT=%s ERRORS=%d" % [OUTPUT, errors])
	OS.remove_logger(_log)
	quit(1 if errors > 0 else 0)
