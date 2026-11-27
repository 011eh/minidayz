extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var table = load("res://game/breach_wave_table.tres")
	var errors := 0
	if table == null or not table.validation_errors().is_empty():
		errors += 1
	var expected_one := [2, 8, 10, 10, 15, 8]
	var expected_two := [4, 16, 20, 20, 30, 16]
	for index in table.waves.size():
		if table.waves[index].total(1) != expected_one[index] or table.waves[index].total(2) != expected_two[index]:
			errors += 1
	var controller = load("res://game/breach_wave_controller.gd").new()
	var groups = load("res://loot/airdrop_table.gd").DropGroup
	var expected_groups := [
		[groups.WEAPONS_AMMO, groups.ELITE_WEAPONS],
		[groups.MEDICAL, groups.ADVANCED_WEAPONS],
		[groups.DEFENSE_SUPPLIES, groups.ADVANCED_WEAPONS],
		[groups.MAINTENANCE, groups.ADVANCED_WEAPONS],
	]
	for wave in range(1, 5):
		controller.active_wave = wave
		controller.wave_number = wave
		var actual: Array = controller._supply_groups(wave)
		if actual != expected_groups[wave - 1]:
			errors += 1
	for wave in [5, 6]:
		controller.active_wave = wave
		controller.wave_number = wave
		var actual: Array = controller._supply_groups(wave)
		if actual[0] not in [groups.ELITE_WEAPONS,
			groups.DEFENSE_SUPPLIES, groups.MEDICAL,
			groups.MAINTENANCE] or actual[1] not in [groups.WEAPONS_AMMO,
			groups.ADVANCED_WEAPONS]:
			errors += 1
	controller.free()
	print("BREACH_WAVES checks=20 errors=%d" % errors)
	quit(1 if errors > 0 else 0)
