extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/inventory/inventory.png"
const PROJECT_GORKA_PANTS := 112 # 本项目物品 id 112：Gorka Pants
const PROJECT_ARMY_HELMET := 119 # 本项目物品 id 119：Army Helmet
const PROJECT_ASSAULT_VEST := 137 # 本项目物品 id 137：Assault Vest
const PROJECT_MOUNTAIN_BACKPACK := 147 # 本项目物品 id 147：Mountain Backpack
const PROJECT_HATCHET := 151 # 本项目物品 id 151：Hatchet
const PROJECT_AK_74 := 167 # 本项目物品 id 167：AK-74
const PROJECT_AMPHIBIA := 190 # 本项目物品 id 190：Amphibia
const EQUIPMENT := [ItemTestIds.PROJECT_DOWN_JACKET, PROJECT_GORKA_PANTS, PROJECT_ARMY_HELMET,
	PROJECT_ASSAULT_VEST, PROJECT_MOUNTAIN_BACKPACK, PROJECT_HATCHET, PROJECT_AK_74, PROJECT_AMPHIBIA]

var _log := Support.EngineLog.new()
var _errors := 0
var _output := OUTPUT

func _ready() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--out"], ["--default-window"])
	if args.has("error"):
		print("ERROR " + str(args.error))
		OS.remove_logger(_log)
		get_tree().quit(1)
		return
	_output = args.get("--out", OUTPUT)
	DirAccess.make_dir_recursive_absolute(_output.get_base_dir())
	if not "--default-window" in OS.get_cmdline_user_args():
		get_tree().root.mode = Window.MODE_WINDOWED
		get_tree().root.size = Vector2i(1080, 720)
	get_tree().root.position = Vector2i(-20000, -20000)
	var scene: Node2D = load("res://test/pickup_test.tscn").instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	var player := scene.get_node("Player") as Node2D
	var inventory := player.get(&"inventory") as PlayerInventory
	for project_item_id in EQUIPMENT:
		var item := _find_ground_item(scene, project_item_id)
		if item == null or not inventory.put_to_inventory(item):
			_errors += 1
		else:
			print("EQUIPPED 本项目物品 id %d（%s）" % [project_item_id, item.get_item_name()])
	var water := _find_ground_item(scene, ItemTestIds.PROJECT_WATER_BOTTLE) as NumberItem
	var ammo := _find_ground_item(scene, ItemTestIds.PROJECT_545_AMMO) as NumberItem
	if water != null and ammo != null:
		water.water_remaining = 75
		ammo.number = 30
		inventory.put_to_inventory(water)
		inventory.put_to_inventory(ammo)
	for project_item_id in [ItemTestIds.PROJECT_WATER_BOTTLE, PROJECT_MOUNTAIN_BACKPACK]:
		var preview := WorldItem.create(ItemCreator.create_item_from_id(project_item_id))
		scene.add_child(preview)
		preview.global_position = player.global_position + Vector2(8, 0)
	var inventory_ui := scene.get_node("CanvasLayer/InventoryUI") as Control
	inventory_ui.visible = true
	for frame in range(12):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout
	var ground_cards := inventory_ui.get_node("%PickPileItems").get_children()
	if ground_cards.size() < 2:
		_errors += 1
		print("ERROR 地面卡片截图缺少水瓶或背包")
	for card in ground_cards:
		var name_label := card.get_node("Info/Text/Name") as Label
		var value_label := card.get_node("Info/Text/NumberOrDurability") as Label
		print("GROUND_CARD_TEXT name=%s size=%s minimum=%s value_y=%f" %
			[name_label.text, name_label.size, name_label.get_minimum_size(), value_label.position.y])
		if name_label.text.is_empty() or value_label.text.is_empty() \
				or name_label.size.y < name_label.get_minimum_size().y \
				or value_label.position.y < name_label.position.y + name_label.size.y:
			_errors += 1
			print("ERROR 地面卡片名称与数值标签的容器布局不完整")
	await RenderingServer.frame_post_draw
	var save_error := get_tree().root.get_texture().get_image().save_png(_output)
	print("INVENTORY_DISPLAY window=%s logical=%s scale=%s" % [get_tree().root.size,
		get_tree().root.get_visible_rect().size, get_tree().root.get_stretch_transform().get_scale()])
	if save_error != OK:
		_errors += 1
	var ammo_card: InventoryCard
	for gear_ui in [inventory_ui.get_node("%PlayerSlot"), inventory_ui.get_node("%ClothesCard"),
			inventory_ui.get_node("%PantsCard"), inventory_ui.get_node("%VestCard"), inventory_ui.get_node("%BackpackCard")]:
		for card in gear_ui.item_uis:
			if card.item == ammo:
				ammo_card = card
	if ammo_card == null:
		_errors += 1
	else:
		var menu := inventory_ui.get(&"item_menu") as ItemUIMenu
		menu.set_active(ammo_card, ammo.get_item_name(), ammo_card.item_actions.create_options(ammo))
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not get_tree().root.get_visible_rect().encloses(menu.get_menu_rect()):
			_errors += 1
		save_error = get_tree().root.get_texture().get_image().save_png(_output.get_base_dir().path_join("menu.png"))
		if save_error != OK:
			_errors += 1
		print("INVENTORY_MENU_SCREENSHOT options=%d error=%d" % [menu.option_buttons.size(), save_error])
		menu.close()
		var dialog := inventory_ui.get_node("SplitItemDialog") as SplitItemDialog
		dialog.show_dialog(ammo)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		save_error = get_tree().root.get_texture().get_image().save_png(_output.get_base_dir().path_join("split.png"))
		if save_error != OK:
			_errors += 1
		print("INVENTORY_SPLIT_SCREENSHOT amount=%d error=%d" % [dialog.get_node("%SpinBox").value, save_error])
		dialog.cancel()
	scene.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			print("ERROR " + event.message)
			_errors += 1
	print("SNAPSHOT=%s EQUIPMENT=%d ERRORS=%d" % [_output, EQUIPMENT.size(), _errors])
	OS.remove_logger(_log)
	get_tree().quit(1 if _errors > 0 else 0)

func _find_ground_item(scene: Node, project_item_id: int) -> Item:
	for child in scene.get_children():
		if child is WorldItem and child.get_item_id() == project_item_id:
			return child.instance
	return null
