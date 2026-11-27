extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT_DIRECTORY := "res://dev_res/verify/out/inventory_layout"
const PANEL_ART_SIZE := Vector2(362, 283)
const PANEL_ART_HOTSPOT := Vector2(181, 146)

var _checks := 0
var _errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := Support.parse_args(OS.get_cmdline_user_args(), ["--out", "--locale"], ["--capture", "--capture-primary"])
	if args.has("error"):
		_check(false, args.error)
		_finish()
		return
	var locale: String = args.get("--locale", "en")
	if locale not in ["en", "zh"]:
		_check(false, "unsupported interface locale")
		_finish()
		return
	TranslationServer.set_locale(locale)
	var output: String = args.get("--out", OUTPUT_DIRECTORY)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.position = Vector2i(-20000, -20000)
	var scene = load("res://test/pickup_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var ui = scene.get_node("CanvasLayer/InventoryUI")
	var inventory = scene.get_node("Player").inventory
	var equipment = load("res://dev_res/verify/snapshot_inventory_steps.gd").EQUIPMENT
	for project_item_id in equipment:
		var found := false
		for node in scene.get_children():
			if node is WorldItem and node.get_item_id() == project_item_id:
				found = inventory.put_to_inventory(node.instance)
				break
		_check(found, "equip named item from snapshot fixture")
	for project_item_id in [ItemTestIds.PROJECT_WATER_BOTTLE, load("res://dev_res/verify/snapshot_inventory_steps.gd").PROJECT_MOUNTAIN_BACKPACK]:
		var ground = WorldItem.create(ItemCreator.create_item_from_id(project_item_id))
		scene.add_child(ground)
		ground.global_position = scene.get_node("Player").global_position + Vector2(8, 0)
	var ammunition = ItemCreator.create_item_from_id(ItemTestIds.PROJECT_545_AMMO)
	ammunition.number = 30
	_check(inventory.put_to_inventory(ammunition), "store named ammunition fixture")
	ui.open_inventory()
	await _settle()
	_check(ui.pick_pile_item_ui.get_child_count() >= 2, "ground list fixture")
	var ammunition_card: Control
	for gear in [ui.player_slot, ui.clothes_card, ui.pants_card, ui.vest_card, ui.backpack_card]:
		for card in gear.item_uis:
			if card.item == ammunition:
				ammunition_card = card
	_check(ammunition_card != null, "bound ammunition card")
	var before: Dictionary = inventory.data.to_dict()
	for dimensions in [Vector2i(1280,720), Vector2i(2340,1080), Vector2i(1024,768), Vector2i(2560,1080), Vector2i(960,540)]:
		root.size = dimensions
		await _settle()
		_check(root.size == dimensions, "requested client size")
		_check_layout(ui)
		if args.has("--capture") or args.has("--capture-primary"):
			await _capture(output.path_join("inventory-%dx%d.png" % [dimensions.x, dimensions.y]))
		await _check_overlays(ui, ammunition_card, output, "%dx%d" % [dimensions.x, dimensions.y], args.has("--capture"))
	root.size = Vector2i(2340,1080)
	ui.layout.safe_area_override = Rect2(100,30,2160,1000)
	await _settle()
	_check_layout(ui)
	if args.has("--capture") or args.has("--capture-primary"):
		await _capture(output.path_join("inventory-safe-area.png"))
	await _check_overlays(ui, ammunition_card, output, "safe-area", args.has("--capture"))
	var saved_position: Vector2 = ui.panel.position
	ui.panel.position.x = -ui.panel.size.x
	_check(_layout_errors(ui).has("panel outside safe area"), "reject offscreen panel counterexample")
	ui.panel.position = saved_position
	ui.panel.scale = Vector2(1.1, 1.1)
	_check(_layout_errors(ui).has("panel art dimensions"), "reject fractional art scale counterexample")
	ui.panel.scale = Vector2.ONE
	var saved_card_position: Vector2 = ui.pants_card.position
	ui.pants_card.position = ui.clothes_card.position
	_check(_layout_errors(ui).has("equipment cards overlap"), "reject overlapping cards counterexample")
	ui.pants_card.position = saved_card_position
	var slot: Control = ui.backpack_card.item_uis[0]
	var saved_slot_position := slot.position
	slot.position.x += 1.0
	_check(_layout_errors(ui).has("slot art anchor"), "reject shifted slot counterexample")
	slot.position = saved_slot_position
	_check_layout(ui)
	_check(inventory.data.to_dict() == before, "layout preserves inventory data")
	var parent: Node = ui.get_parent()
	parent.remove_child(ui)
	parent.add_child(ui)
	await _settle()
	_check_layout(ui)
	_check(ui.is_open, "reentry preserves opened state")
	scene.queue_free()
	await process_frame
	await process_frame
	_finish()

func _check_overlays(ui: Control, card: Control, output: String, suffix: String, capture: bool) -> void:
	var menu: Control = ui.get(&"item_menu")
	var dialog: Control = ui.get_node("%SplitItemDialog")
	menu.layout.safe_area_override = ui.layout.safe_area_override
	dialog.layout.safe_area_override = ui.layout.safe_area_override
	menu.set_active(card, card.item.get_item_name(), card.item_actions.create_options(card.item))
	await _settle()
	_check(_menu_errors(menu).is_empty(), "action menu layout " + str(_menu_errors(menu)))
	if capture:
		await _capture(output.path_join("menu-" + suffix + ".png"))
	var saved: Vector2 = menu.surface.position
	menu.surface.position.x = -menu.surface.size.x
	_check(_menu_errors(menu).has("menu outside safe area"), "reject offscreen action menu counterexample")
	menu.surface.position = saved
	menu.close()
	dialog.show_dialog(card.item)
	await _settle()
	_check(_dialog_errors(dialog).is_empty(), "split dialog layout " + str(_dialog_errors(dialog)))
	if capture:
		await _capture(output.path_join("split-" + suffix + ".png"))
	var saved_position: Vector2 = dialog.background.position
	dialog.background.position.x = -dialog.background.size.x
	_check(_dialog_errors(dialog).has("dialog outside safe area"), "reject offscreen split dialog counterexample")
	dialog.background.position = saved_position
	dialog.cancel()
	print("INVENTORY_OVERLAYS window=%s menu_scale=%d dialog_scale=%d" % [root.size, menu.layout.art_scale, dialog.layout.art_scale])

func _menu_errors(menu: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	var safe := _screen_rect(menu.layout.content)
	var rect: Rect2 = root.get_screen_transform() * menu.get_menu_rect()
	if not safe.grow(0.01).encloses(rect):
		failures.append("menu outside safe area")
	if not _screen_rect(menu.surface).size.is_equal_approx(Vector2(122,20) * menu.layout.art_scale):
		failures.append("menu art dimensions")
	for index in menu.option_buttons.size():
		var option: Control = menu.option_buttons[index]
		if not _screen_rect(option).size.is_equal_approx(Vector2(122,26) * menu.layout.art_scale):
			failures.append("action row art dimensions")
		if not option.position.is_equal_approx(Vector2(0,24 * (menu.option_buttons.size() - index - 1))):
			failures.append("action row upward order")
	return failures

func _dialog_errors(dialog: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	var safe := _screen_rect(dialog.layout.content)
	var rect := _screen_rect(dialog.background)
	if not safe.grow(0.01).encloses(rect):
		failures.append("dialog outside safe area")
	if not rect.size.is_equal_approx(Vector2(203,221) * dialog.layout.art_scale):
		failures.append("dialog art dimensions")
	if not dialog.background.position.is_equal_approx(((dialog.layout.content.size - dialog.background.size) / 2).floor()):
		failures.append("dialog centering")
	var controls: Array[Control] = [dialog.get_node("%ItemLabel"), dialog.get_node("%ItemIcon"), dialog.get_node("%SpinBox"), dialog.get_node("%Button")]
	var previous: Array[Rect2] = []
	for control in controls:
		var bounds := _screen_rect(control)
		if not rect.encloses(bounds):
			failures.append("split control outside panel")
		for earlier in previous:
			if earlier.intersects(bounds):
				failures.append("split controls overlap")
		previous.append(bounds)
	return failures

func _layout_errors(ui: Control) -> PackedStringArray:
	var failures := PackedStringArray()
	var panel: Control = ui.panel
	var layout: Control = ui.layout
	var safe: Rect2 = _screen_rect(layout.content)
	var panel_rect := _screen_rect(panel)
	var expected: int = layout.art_scale
	var client_safe := Rect2(Vector2.ZERO, Vector2(root.size))
	if layout.safe_area_override.has_area():
		client_safe = client_safe.intersection(layout.safe_area_override)
	var screen_safe := Rect2(root.get_screen_transform().origin + client_safe.position, client_safe.size)
	if not screen_safe.grow(0.01).encloses(safe):
		failures.append("content outside display safe area")
	if not safe.grow(0.01).encloses(panel_rect):
		failures.append("panel outside safe area")
	if not panel_rect.size.is_equal_approx(PANEL_ART_SIZE * expected):
		failures.append("panel art dimensions")
	if not panel_rect.position.is_equal_approx(panel_rect.position.round()):
		failures.append("panel pixel alignment")
	var expected_position: Vector2 = (layout.content.size * 0.5 - PANEL_ART_HOTSPOT).floor()
	if not panel.position.is_equal_approx(expected_position):
		failures.append("panel hotspot centering")
	var cards: Array = [ui.player_slot, ui.clothes_card, ui.pants_card, ui.vest_card,
		ui.backpack_card, ui.helmet_card, ui.main_weapon_card, ui.pistol_card, ui.melee_weapon_card]
	var card_rects: Array[Rect2] = []
	for card in cards:
		if not card.is_visible_in_tree():
			continue
		var rect := _screen_rect(card)
		if not panel_rect.grow(0.01).encloses(rect):
			failures.append("equipment card outside panel")
		for previous in card_rects:
			if previous.grow(-0.01).intersects(rect.grow(-0.01)):
				failures.append("equipment cards overlap")
		card_rects.append(rect)
	var gear_anchors := {ui.vest_card: Vector2(128,12), ui.clothes_card: Vector2(128,78),
		ui.pants_card: Vector2(128,142), ui.backpack_card: Vector2(128,208), ui.player_slot: Vector2(239,91)}
	for card in gear_anchors:
		if not card.position.is_equal_approx(gear_anchors[card]):
			failures.append("gear art anchor")
		for index in range(card.item_uis.size()):
			var slot: Control = card.item_uis[index]
			if not slot.is_visible_in_tree():
				continue
			var expected_slot := Vector2(31 * index, 30)
			if card == ui.player_slot:
				expected_slot = Vector2.ZERO
			var local_position: Vector2 = card.get_global_transform_with_canvas().affine_inverse() * slot.get_global_transform_with_canvas().origin
			if not local_position.is_equal_approx(expected_slot):
				failures.append("slot art anchor")
			if not _screen_rect(slot).size.is_equal_approx(Vector2(30,30) * expected):
				failures.append("slot art dimensions")
	var ground_list: Control = ui.pick_pile_item_ui
	for row in ground_list.get_children():
		if not row.size.is_equal_approx(Vector2(108,33)):
			failures.append("ground row art dimensions")
		if not is_equal_approx(row.position.y, row.get_index() * 36.0):
			failures.append("ground row spacing")
		var name_label: Label = row.get_node("Info/Text/Name")
		var value_label: Label = row.get_node("Info/Text/NumberOrDurability")
		if value_label.position.y < name_label.position.y + name_label.size.y:
			failures.append("ground text overlap")
	return failures

func _check_layout(ui: Control) -> void:
	var failures := _layout_errors(ui)
	_check(failures.is_empty(), "inventory layout " + str(failures))
	print("INVENTORY_LAYOUT window=%s scale=%d panel=%s failures=%s" % [root.size,
		ui.layout.art_scale, _screen_rect(ui.panel), failures])

func _screen_rect(control: Control) -> Rect2:
	return root.get_screen_transform() * control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func _capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(path) == OK, "save inventory capture")

func _settle() -> void:
	for frame in range(8):
		await process_frame
		await create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("FAIL " + message)

func _finish() -> void:
	print("INVENTORY_LAYOUT checks=%d errors=%d" % [_checks, _errors])
	quit(0 if _errors == 0 else 1)
