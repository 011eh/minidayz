extends SceneTree

const Support = preload("res://dev_res/verify/verify_support.gd")
const TABLE := "res://dev_res/verify/baseline/player_frames.json"
const ACTIONS := [&"Idle", &"Run", &"Aim", &"MeleeAttack"]
const TIMES := [0.0, 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.4]
var _log := Support.EngineLog.new()

func _initialize() -> void:
	OS.add_logger(_log)
	call_deferred("_run")

func _run() -> void:
	var player = load("res://character/player/player.tscn").instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	player.status.set_physics_process(false)
	player.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var starts := [Vector2.ZERO, Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN,
		Vector2(1, 1).normalized(), Vector2(-1, 1).normalized(),
		Vector2(-1, -1).normalized(), Vector2(1, -1).normalized()]
	var directions := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE.normalized(), Vector2.DOWN,
		Vector2(-1, 1).normalized(), Vector2.LEFT, Vector2(-1, -1).normalized(), Vector2.UP, Vector2(1, -1).normalized()]
	for degree in [44, 46, 134, 136, 224, 226, 314, 316]:
		directions.append(Vector2.RIGHT.rotated(deg_to_rad(degree)))
	var rows := []
	for action in ACTIONS:
		for weapon in range(3):
			if action == &"Aim" and weapon == 2:
				continue
			for start_index in starts.size():
				for direction_index in directions.size():
					_show(player, &"Idle", weapon, starts[start_index])
					player.animator.tree.advance(0.0)
					_show(player, action, weapon, directions[direction_index])
					var previous := 0.0
					for sample in TIMES:
						player.animator.tree.advance(sample - previous)
						previous = sample
						var frames := []
						for layer in player.get_node("Sprites").get_children():
							frames.append(layer.frame)
						rows.append([str(action), weapon, start_index, direction_index, sample, frames])
	var errors := 0
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	if not expected is Array or expected.size() != rows.size():
		errors += 1
	else:
		var normalized: Array = JSON.parse_string(JSON.stringify(rows))
		for index in rows.size():
			if normalized[index] != expected[index]:
				if errors < 10:
					print("FRAME_MISMATCH actual=%s expected=%s" % [rows[index], expected[index]])
				errors += 1
	player.queue_free()
	await process_frame
	await process_frame
	for event in _log.take_events():
		if event.type != Logger.ERROR_TYPE_WARNING:
			errors += 1
			print("FAIL ENGINE " + event.message)
	print("PLAYER_FRAME_SAMPLES=%d LAYERS=9 ERRORS=%d" % [rows.size(), errors])
	OS.remove_logger(_log)
	quit(int(errors > 0))

func _show(player, action: StringName, weapon: int, direction: Vector2) -> void:
	var slots := [player.inventory.EquipmentType.MAIN_WEAPON, player.inventory.EquipmentType.PISTOL, player.inventory.EquipmentType.MELEE_WEAPON]
	player.animator.show_pose(action, slots[weapon], direction, true)
