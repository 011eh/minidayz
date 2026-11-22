extends Node

## Screenshot steps for snapshot_combat.gd; loaded after autoload registration.

const SCENE := "res://test/combat_test.tscn"
const OUTPUT_DIR := "res://dev_res/verify/out/combat"

var _errors := 0

func run() -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var range_scene: Node2D = load(SCENE).instantiate()
	get_tree().root.add_child(range_scene)
	await _frames(6)
	var player: Player = range_scene.get_node("Entities/Player")
	player.set_physics_process(false)
	player.status.process_mode = Node.PROCESS_MODE_DISABLED
	var near_dummy: CombatDummy = range_scene.get_node("Entities/Dummy")
	var far_dummy: CombatDummy = range_scene.get_node("Entities/Dummy2")
	var firer := player.ranged_firer
	firer.rng.seed = 7
	player.melee_attacker.rng.seed = 7

	player.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	_check(player.melee_attacker.swing(Vector2.DOWN), "挥击开始")
	player.animator.show_pose(PlayerState.MELEE_ATTACK, player.weapon_hands.held_slot, Vector2.DOWN, true)
	await _frames(6)
	_check(near_dummy.received.size() == 1, "近战命中相邻测试靶")
	await _capture("melee_hit.png")
	print("SNAPSHOT melee hits=%d damage=%s" % [near_dummy.received.size(), near_dummy.received.map(func(info: DamageInfo) -> float: return info.amount)])
	await _frames(30)

	player.state_machine.transition_to("Idle")
	player.weapon_hands.request(PlayerInventory.EquipmentType.PISTOL)
	player.state_machine.transition_to("Aim")
	var target := far_dummy.global_position + Vector2(0, -14)
	player.animator.show_pose(PlayerState.AIM, player.weapon_hands.held_slot, Vector2.RIGHT)
	var pistol := firer.current_weapon()
	var before := pistol.get_round_count()
	firer.dispersion = pistol.get_resource().basic_spread
	firer.cooldown_remaining = 0.0
	_check(firer.fire(pistol, firer.muzzle.global_position.direction_to(target)), "手枪开火")
	await _frames(1)
	_check(pistol.get_round_count() == before - 1, "手枪弹仓减一")
	await _capture("pistol_shot.png")
	print("SNAPSHOT pistol rounds %d->%d far_hits=%d hud=%s" % [before, pistol.get_round_count(), far_dummy.received.size(),
		range_scene.get_node("UI/WeaponHUD/Ammo").text])
	await _frames(30)

	var shotgun := ItemCreator.create_item_from_id(ItemTestIds.PROJECT_REMINGTON_870) as RangedWeapon
	player.inventory.put_to_inventory(shotgun)
	shotgun.reload(firer.find_reload_ammo(shotgun))
	player.weapon_hands.switch_timer.stop()
	player.state_machine.transition_to("Idle")
	player.weapon_hands.request(PlayerInventory.EquipmentType.MAIN_WEAPON)
	player.state_machine.transition_to("Aim")
	player.animator.show_pose(PlayerState.AIM, player.weapon_hands.held_slot, Vector2.RIGHT)
	far_dummy.clear()
	var shells := shotgun.get_round_count()
	firer.dispersion = shotgun.get_resource().basic_spread
	firer.cooldown_remaining = 0.0
	_check(firer.fire(shotgun, firer.muzzle.global_position.direction_to(target)), "霰弹开火")
	await _frames(1)
	await _capture("shotgun_shot.png")
	print("SNAPSHOT shotgun shells %d->%d pellet_hits=%d hud=%s" % [shells, shotgun.get_round_count(), far_dummy.received.size(),
		range_scene.get_node("UI/WeaponHUD/Ammo").text])
	range_scene.queue_free()
	await _frames(2)
	return _errors

func _capture(file_name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := OUTPUT_DIR.path_join(file_name)
	_check(image.save_png(path) == OK, "保存截图 " + path)
	print("SNAPSHOT_FILE " + path)

func _frames(count: int) -> void:
	for frame in range(count):
		await get_tree().physics_frame
		await get_tree().create_timer(0.0, true, true, true).timeout

func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors += 1
		print("FAIL " + message)
