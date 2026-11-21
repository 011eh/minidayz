extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const OUTPUT := "res://dev_res/verify/out/player_actions"
var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	root.size = Vector2i(900, 600)
	var player = load("res://character/player/player.tscn").instantiate()
	root.add_child(player)
	player.global_position = Vector2(500, 500)
	player.get_node("Camera2D").zoom = Vector2(8, 8)
	player.get_node("Camera2D").limit_left = -10000
	player.get_node("Camera2D").limit_top = -10000
	player.set_physics_process(false)
	player.status.set_physics_process(false)
	var creator = load("res://item/item_creator.gd")
	var ids = load("res://item/item_ids.gd")
	for id in [ids.PROJECT_DOWN_JACKET, ids.PROJECT_MOUNTAIN_BACKPACK, ids.PROJECT_M4_CARBINE, ids.PROJECT_PM, ids.PROJECT_CROWBAR]:
		player.inventory.put_to_inventory(creator.create_item_from_id(id))
	var slots = player.inventory.EquipmentType
	var shots := 0
	for slot in [slots.MELEE_WEAPON, slots.MAIN_WEAPON, slots.PISTOL]:
		player.weapon_hands.set_held(slot)
		for action in [&"Idle", &"Run", &"Aim", &"MeleeAttack"]:
			if (action == &"Aim" and slot == slots.MELEE_WEAPON) or (action == &"MeleeAttack" and slot != slots.MELEE_WEAPON):
				continue
			player.animator.show_pose(action, slot, Vector2.RIGHT, true)
			await _frames(6)
			await RenderingServer.frame_post_draw
			var screenshot := root.get_texture().get_image()
			var path := OUTPUT.path_join("%s_%s.png" % [str(action).to_lower(), str(slot)])
			if screenshot.save_png(path) != OK:
				_log.events.append({"type": Logger.ERROR_TYPE_ERROR, "message": "截图保存失败"})
			shots += 1
	player.status.health = 0.0
	await _frames(40)
	await RenderingServer.frame_post_draw
	var errors := int(root.get_texture().get_image().save_png(OUTPUT.path_join("dead.png")) != OK)
	player.queue_free()
	await _frames(4)
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			errors += 1
			print("FAIL ENGINE " + event.message)
	print("PLAYER_ACTION_SCREENSHOTS=%d ERRORS=%d" % [shots + 1, errors])
	OS.remove_logger(_log)
	quit(int(errors > 0))

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await create_timer(0.0, true, true, true).timeout
