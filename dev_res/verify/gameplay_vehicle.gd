extends Node

const Support = preload("res://dev_res/verify/verify_support.gd")
const EXPECTED := {
	"uaz": {"health": 800.0, "fuel": 150.0, "spawn_fuel": [0.0, 50.0],
		"top_speed": 225.0, "top_time": 0.9, "turn": 150.0, "stalled_drift": 100.0,
		"forward_fuel": 5.0, "reverse_fuel": 7.0},
	"volga": {"health": 550.0, "fuel": 100.0, "spawn_fuel": [0.0, 25.0],
		"top_speed": 275.0, "top_time": 1.1, "turn": 125.0, "stalled_drift": 75.0,
		"forward_fuel": 7.0, "reverse_fuel": 5.0},
}
const EXPECTED_GEOMETRY := {
	"uaz": {"size": Vector2(66, 31), "hotspot": Vector2(0.5, 0.40625)},
	"volga": {"size": Vector2(79, 35), "hotspot": Vector2(0.5056179761886597, 0.4000000059604645)},
}
const EXPECTED_WORLD_SOURCES := {
	82: {"name": &"Water Bottle", "provider": &"water_fill"},
	83: {"name": &"Canteen", "provider": &"water_fill"},
	93: {"name": &"Basic Fishing Rod", "provider": &"fishing"},
	94: {"name": &"Spinning Fishing Rod", "provider": &"fishing"},
}
const EXPECTED_RAW_FOOD := {
	68: &"Rabbit Meat", 70: &"Raw Steak", 72: &"Herring",
	73: &"Perch", 74: &"Ruffe", 75: &"Salmon",
}
const EXPECTED_PLANTING_SOURCES := {
	"res://item/res/craft/tomato_seeds_pack.tres": &"Tomato Seeds Pack",
	"res://item/res/craft/pepper_seeds_pack.tres": &"Pepper Seeds Pack",
	"res://item/res/craft/zucchini_seeds_pack.tres": &"Zucchini Seeds Pack",
	"res://item/res/status_item/tomato.tres": &"Tomato",
	"res://item/res/status_item/bell_pepper.tres": &"Bell Pepper",
	"res://item/res/status_item/zucchini.tres": &"Zucchini",
}
const EXPECTED_DEPLOYMENT_SOURCES := {
	&"fence": {"res://item/res/number_item/wood_sticks.tres": 5, "res://item/res/number_item/wood_piles.tres": 1},
	&"campfire": {"res://item/res/number_item/campfire_kit.tres": 1},
	&"tent": {"res://item/res/gear/civilian_tent.tres": 1},
	&"bear_trap": {"res://item/res/number_item/bear_trap.tres": 1},
	&"landmine": {"res://item/res/number_item/landmine.tres": 1},
	&"claymore": {"res://item/res/number_item/claymore.tres": 1},
	&"barbed_wire": {"res://item/res/number_item/barbed_wire.tres": 1},
}

var _cases: Array[Dictionary] = []
var _failed := false
var _case_name := ""
var _resource: VehicleResource
var _motion: VehicleMotion
var _expected: Dictionary
var _host: Node2D
var _player: Player
var _car: DrivableVehicle

func run(args: Dictionary, engine_log: Support.EngineLog) -> Dictionary:
	_register()
	var count := 0
	var failed := 0
	for entry in _cases:
		if args.has("--case") and not args["--case"] in entry.name:
			continue
		count += 1
		_failed = false
		_case_name = entry.name
		_resource = load("res://vehicle/res/%s.tres" % entry.type)
		_expected = EXPECTED[entry.type]
		_motion = VehicleMotion.new()
		_motion.resource = _resource
		if entry.get("scene", false):
			_create_scene()
		await entry.callback.call()
		if is_instance_valid(_host):
			_host.queue_free()
			await _frames(3)
		_host = null
		for event in engine_log.take_events():
			if event.type != Logger.ERROR_TYPE_WARNING:
				_check(false, "ENGINE " + event.message)
		failed += int(_failed)
		print("CASE=%s RESULT=%s" % [_case_name, "FAIL" if _failed else "PASS"])
	return {"cases": count, "failed": failed + int(count == 0)}

func _register() -> void:
	for key in EXPECTED:
		_add(key, "resource_values_and_spawn_choices", _resource_values)
		_add_scene(key, "body_geometry_contract_size_hotspot_and_exit", _body_geometry_contract)
		_add_scene(key, "body_geometry_contract_narrow_gap", _body_geometry_gap)
		_add(key, "forward_acceleration_and_top_speed", _forward)
		_add(key, "reverse_acceleration_braking_and_top_speed", _reverse)
		_add(key, "fuel_for_fixed_duration_and_idle", _fuel)
		_add(key, "steering_reverse_and_drift_recovery", _steering)
		_add(key, "stalled_and_wrecked_motion", _stalled)
		_add(key, "motion_fractional_steps_and_angle_wrap", _fractional)
		_add(key, "motion_contract_coasting_and_drive_profile", _coasting_profile)
		_add(key, "motion_contract_speed_scaled_steering", _steering_speed_scale)
		_add(key, "motion_contract_sustained_turn_boundary", _sustained_turn)
		_add_scene(key, "motion_contract_engine_pitch", _engine_pitch)
		_add_scene(key, "motion_contract_fuel_exhaustion_coasting", _fuel_coasting_profile)
		_add_scene(key, "motion_contract_unoccupied_coasting_profile", _unoccupied_coasting_profile)
		_add(key, "invalid_data_and_motion_inputs", _invalid)
		_add_scene(key, "driver_state_and_camera_restoration", _driver_state)
		_add_scene(key, "driver_exit_without_fuel_and_when_wrecked", _exit_states)
		_add_scene(key, "driver_input_locks_and_rebinding", _input_locks)
		_add_scene(key, "input_contract_independent_accelerators", _independent_accelerators)
		_add_scene(key, "input_contract_world_menus_and_rebinding", _world_menu_controls)
		_add_scene(key, "driver_follow_and_interaction_input", _follow_and_input)
		_add_scene(key, "fuel_boundary_and_actual_consumption", _actual_fuel)
		_add_scene(key, "cabin_heat_and_weather_exposure", _cabin_heat)
		_add_scene(key, "driver_creature_and_acid_immunity", _immunity)
		_add_scene(key, "structure_projectiles_and_driver_death", _damage_and_death)
		_add_scene(key, "driver_and_vehicle_tree_cleanup", _tree_cleanup)
		_add_scene(key, "exit_blocked_sides_and_restore_visibility", _exit_blocked)
		_add_scene(key, "entry_permissions_and_observer_reentry", _entry_reentry)
		_add_scene(key, "driver_does_not_trigger_indoor_fade", _indoor_fade)
		_add_scene(key, "driver_inventory_and_consumption_permissions", _driver_inventory)
		for refuelling in [true, false]:
			var action := "refuel" if refuelling else "repair"
			for capped in [false, true]:
				_add_scene(key, "%s_timed_completion_cap_%s" % [action, capped], _maintenance_completion.bind(refuelling, capped))
			for invalid in ["cancel", "actor_moved", "target_moved", "target_queued", "target_removed",
					"target_reparented", "item_changed", "inventory_replaced", "provider_removed", "external_lock",
					"driver_attached", "full_at_completion"]:
				_add_scene(key, "%s_cancel_or_invalid_%s" % [action, invalid], _maintenance_invalid.bind(refuelling, invalid))
			_add_scene(key, "%s_rejections_and_old_menu" % action, _maintenance_rejections.bind(refuelling))
			_add_scene(key, "%s_restore_remaining_and_identity" % action, _maintenance_restore.bind(refuelling))
		_add_scene(key, "driver_world_actions_and_direct_entry", _driver_world_actions)
		_add_scene(key, "driver_raw_food_and_external_completion", _driver_raw_food)
		_add_scene(key, "driver_planting_sources_and_lighting_completion", _driver_planting_and_lighting)
		for kind in ["water_fill", "pump_drink", "fishing", "raw_food"]:
			_add_scene(key, "driver_saved_%s_and_target_release" % kind, _driver_saved_world_action.bind(kind))
		for refuelling in [true, false]:
			_add_scene(key, "maintenance_two_players_capacity_and_world_scope_%s" % refuelling, _maintenance_two_players.bind(refuelling))
		_add_scene(key, "vehicle_hud_values_and_driver_cleanup", _hud_values)
		_add_scene(key, "fuel_warning_contract_thresholds", _low_fuel_warning)
		_add_scene(key, "vehicle_hud_two_players_rebinding_and_tree_lifecycle", _hud_rebinding)
		_add_scene(key, "vehicle_headlight_day_night_and_wreck_smoke", _headlight_and_smoke)
		_add_scene(key, "vehicle_noise_speed_direction_and_timing", _noise_timing)
		_add_scene(key, "vehicle_noise_world_isolation_and_coasting", _noise_isolation)
		_add_scene(key, "noise_clock_contract_parked_intervals_and_lateness", _noise_clock_contract)
		_add_scene(key, "noise_service_contract_shared_deadline_pause_and_respawn", _noise_service_contract)
		_add_scene(key, "vehicle_impact_audio_and_explosion_lifetime", _explosion_effect)
		_add_scene(key, "vehicle_damage_sources_and_foreign_world", _vehicle_damage_sources)
		for moving_car in [true, false]:
			for empty_fuel in [true, false]:
				_add_scene(key, "damage_path_contract_tank_%s_empty_%s" % [moving_car, empty_fuel], _tank_damage_path.bind(moving_car, empty_fuel))
		for attacker_kind in ["fists", "fire_axe", "creature_swing"]:
			_add_scene(key, "damage_path_contract_melee_%s" % attacker_kind, _melee_damage_path.bind(attacker_kind))
		for lethal in [false, true]:
			_add_scene(key, "damage_path_contract_shrapnel_lethal_%s" % lethal, _shrapnel_damage_path.bind(lethal))
		for weapon in ["pm", "remington_870", "shooter_bullet", "shooter_pellets"]:
			_add_scene(key, "projectile_damage_contract_%s" % weapon, _projectile_damage_path.bind(weapon, ""))
		for bow in ["improvised_bow", "crossbow"]:
			for ammo in ["crafted_arrow", "composite_arrow"]:
				_add_scene(key, "projectile_damage_contract_%s_%s" % [bow, ammo], _projectile_damage_path.bind(bow, ammo))
		_add_scene(key, "obstacle_structure_registration_and_projectiles", _obstacle_structures)
		for scene in ["obst_fence_h", "obst_fence_v", "trash_container_h", "trash_container_v",
				"lavka_h", "lavka_v", "barricade_h", "barricade_v"]:
			_add_scene(key, "crush_%s_forward" % scene, _obstacle_collision.bind(scene, 150.0, true))
			_add_scene(key, "crush_%s_speed_boundary" % scene, _obstacle_collision.bind(scene, 50.0, false))
			_add_scene(key, "crush_%s_above_speed_boundary" % scene, _obstacle_collision.bind(scene, 51.0, true))
			_add_scene(key, "crush_%s_reverse" % scene, _obstacle_collision.bind(scene, -150.0, false))
			for speed in [50.0, -150.0]:
				_add_scene(key, "solid_collision_contract_obstacle_%s_speed_%s" % [scene, speed], _solid_obstacle_sample_contract.bind(scene, speed))
		_add_scene(key, "crush_unoccupied_coasting_vehicle", _unoccupied_collision)
		for speed in [100.0, 150.0, -150.0]:
			_add_scene(key, "hard_wall_speed_%s" % speed, _hard_collision.bind(speed, false))
			_add_scene(key, "other_vehicle_speed_%s" % speed, _hard_collision.bind(speed, true))
		_add_scene(key, "hard_contact_once_until_separation", _contact_once)
		for speeds in [[100.0, 100.0 + 250.0 / 60.0, 0.0], [150.0, 100.0, 30.0], [-150.0, 150.0, 0.0]]:
			_add_scene(key, "solid_collision_contract_sample_%s_current_%s" % [speeds[0], speeds[1]], _solid_sample_contract.bind(speeds[0], speeds[1], speeds[2]))
		_add_scene(key, "solid_collision_contract_sample_interval", _solid_sample_interval)
		_add_scene(key, "solid_collision_contract_sample_after_bounce", _solid_sample_after_bounce)
		_add_scene(key, "solid_collision_contract_shared_world_sample", _solid_shared_sample_contract)
		_add_scene(key, "solid_collision_contract_parked_sample_deadline", _solid_parked_sample_contract)
		for angle in [-45.0, 45.0]:
			_add_scene(key, "solid_collision_contract_oblique_%s" % angle, _solid_oblique_contract.bind(angle))
		for backwards in [false, true]:
			_add_scene(key, "solid_collision_contract_bounce_reverse_%s" % backwards, _solid_bounce_contract.bind(backwards))
		for creature in ["zed_normal", "zed_army", "zed_fast", "zed_buried", "zed_shooter",
				"zed_shooter_puncher", "zed_screamer", "wolf", "deer", "rabbit", "zed_tank"]:
			_add_scene(key, "ram_%s_forward" % creature, _creature_collision.bind(creature, 150.0, true))
			_add_scene(key, "ram_%s_reverse" % creature, _creature_collision.bind(creature, -150.0, true))
		_add_scene(key, "creature_collision_speed_boundary", _creature_collision.bind("zed_normal", 75.0, true))
		_add_scene(key, "creature_collision_reverse_speed_boundary", _creature_collision.bind("zed_normal", -75.0, true))
		_add_scene(key, "creature_collision_without_driver", _creature_collision.bind("zed_normal", 150.0, false))
		for sample in [["zed_normal", 100.0, -25.0], ["zed_normal", -100.0, -150.0],
				["rabbit", 100.0, 50.0], ["rabbit", -100.0, -150.0]]:
			_add_scene(key, "creature_speed_contract_%s_%s" % [sample[0], sample[1]], _creature_speed_contract.bind(sample[0], sample[1], sample[2]))
		_add_scene(key, "surviving_creature_contact_and_separation", _creature_separation)
		_add_scene(key, "surviving_creature_passage_during_motion", _creature_passage)
		_add_scene(key, "lethal_collision_still_destroys_obstacle", _lethal_obstacle)
		for map_seed in [1, 2, 3]:
			_add_scene(key, "straight_road_generation_seed_%d" % map_seed, _road_generation.bind(map_seed))
		_add_scene(key, "same_type_respawn_and_persistent_identity", _respawn)
		_add_scene(key, "surface_pause_contract_respawn_remaining", _surface_respawn_pause)
		_add_scene(key, "blocked_road_spawn_retry", _blocked_road)
		_add_scene(key, "spawn_player_rebinding_and_public_events", _spawner_rebinding)
		_add_scene(key, "spawn_binding_and_reentrant_observers", _spawner_guards)
		_add_scene(key, "actual_world_vehicle_generation_and_rebinding", _world_vehicles)

func _make_hud(actor: Player) -> VehicleHUD:
	var hud: VehicleHUD = load("res://gui/vehicle_hud.tscn").instantiate()
	_host.add_child(hud)
	hud.setup(actor)
	return hud

func _hud_values() -> void:
	var hud := _make_hud(_player)
	_check(not hud.visible and hud.vehicle == null, "HUD hidden without driver")
	_check(_car.enter(_player), "enter with HUD bound")
	_check(hud.visible and hud.vehicle == _car and hud.health_bar.max_value == _resource.max_health, "HUD follows bound driver")
	_close(hud.fuel_bar.max_value, _expected.fuel, "HUD fuel maximum for type")
	_close(hud.health_bar.max_value, _expected.health, "HUD condition maximum for type")
	_close(hud.fuel_bar.value, _car.fuel, "HUD initial fuel")
	_car.advance(1.0, 1.0, 0.0)
	_close(hud.fuel_bar.value, _car.fuel, "HUD updates on actual fuel use")
	_car.take_damage(DamageInfo.new(_car.health - _resource.max_health * 0.25 + 1.0, DamageInfo.Source.BULLET))
	_check(hud.health_warning.visible, "damaged condition warning")
	_close(hud.health_bar.value, _car.health, "HUD follows bullet damage")
	_car._set_fuel(0.0)
	_check((hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == "No fuel") and hud.health_warning.visible, "both condition warnings coexist")
	_check(_car.refuel(50.0) and _car.repair(_resource.max_health * 0.25), "fuel and repair signal updates")
	_check((not hud.fuel_warning.visible and not hud.health_warning.visible), "warnings clear after repair and refuel")
	_check(_car.exit() and not hud.visible and hud.vehicle == null, "exit unbinds and hides HUD")
	_close(hud.fuel_bar.value, 0.0, "exit clears stale fuel")
	_player.global_position = _car.global_position
	_check(_car.enter(_player), "reenter before destruction")
	_car.take_damage(DamageInfo.new(_car.health, DamageInfo.Source.COLLISION))
	_check(not hud.visible and hud.vehicle == null and not _player.is_driving(), "destruction hides HUD through normal detach")

func _low_fuel_warning() -> void:
	var hud := _make_hud(_player)
	_check(_car.enter(_player), "enter before fuel warning thresholds")
	var threshold := 225.0 / 7.0 if _resource.key == &"uaz" else 150.0 / 7.0
	_car._set_fuel(threshold + 0.001)
	_check((not hud.fuel_warning.visible and not hud.health_warning.visible), "fuel above threshold has no warning")
	_car._set_fuel(threshold)
	_check((not hud.fuel_warning.visible and not hud.health_warning.visible), "fuel at threshold has no warning")
	_car._set_fuel(threshold - 0.001)
	_check((hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == "Low fuel"), "nonzero fuel below threshold warns")
	_check(not (hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == "No fuel") and _car.engine_ok(), "low fuel engine remains powered")
	_car.take_damage(DamageInfo.new(_expected.health * 0.8, DamageInfo.Source.COLLISION))
	_check((hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == "Low fuel") and hud.health_warning.visible, "low fuel and damage warnings coexist")
	_car._set_fuel(0.0)
	_check((hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == "No fuel") and not (hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == "Low fuel"), "empty tank uses empty fuel warning")
	_car.refuel(threshold - 0.001)
	_check((hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == "Low fuel"), "refuelling below threshold retains warning")
	_car.refuel(0.002)
	_check(not (hud.fuel_warning.visible and hud.fuel_warning.tooltip_text == "Low fuel") and hud.health_warning.visible, "refuelling above threshold clears only fuel warning")
	_car.repair(_expected.health)
	_check((not hud.fuel_warning.visible and not hud.health_warning.visible), "repair clears final condition warning")

func _hud_rebinding() -> void:
	var second: Player = load("res://character/player/player.tscn").instantiate()
	_host.add_child(second)
	second.set_physics_process(false)
	second.status.set_physics_process(false)
	var other: DrivableVehicle = load("res://vehicle/drivable_vehicle.tscn").instantiate()
	other.configure(_resource, {"health": _resource.max_health - 100.0, "fuel": 25.0})
	other.position = _car.position + Vector2(300, 0)
	_host.add_child(other)
	other.set_physics_process(false)
	second.position = other.position
	var hud := _make_hud(_player)
	var other_hud := _make_hud(second)
	_check(_car.enter(_player) and other.enter(second), "two independent drivers enter")
	_check(hud.vehicle == _car and other_hud.vehicle == other, "two HUDs retain their own driver")
	hud.setup(second)
	hud.setup(second)
	_check(hud.vehicle == other, "HUD rebinding and same-binding deduplication")
	_car._set_fuel(1.0)
	_close(hud.fuel_bar.value, 25.0, "old vehicle signals no longer update HUD")
	other._set_fuel(20.0)
	_close(hud.fuel_bar.value, 20.0, "new vehicle signals update HUD")
	_host.remove_child(hud)
	other._set_fuel(15.0)
	_host.add_child(hud)
	await _frames(2)
	_close(hud.fuel_bar.value, 15.0, "HUD resumes fresh state after tree reentry")
	hud.setup(null)
	_check(not hud.visible and hud.vehicle == null, "null binding clears HUD")
	other._set_fuel(10.0)
	_close(hud.fuel_bar.value, 0.0, "null binding retains no vehicle observer")
	hud.setup(_player)
	_car.queue_free()
	await _frames(2)
	_check(not hud.visible and hud.vehicle == null, "actual vehicle free clears HUD")
	_check(other_hud.visible and other_hud.vehicle == other and second.is_driving(), "other HUD and driver unaffected")
	_host.remove_child(second)
	_check(not other_hud.visible and other_hud.player == null, "player tree exit clears binding")
	second.free()

func _headlight_and_smoke() -> void:
	var saved_time := {}
	for field in ["total_minutes", "day_count", "survival_seconds", "_minute_elapsed", "_milestone_index", "_clock_error"]:
		saved_time[field] = TimeSystem.get(field)
	var presentation := _car.get_node(^"Presentation") as VehiclePresentation
	TimeSystem.total_minutes = 60
	TimeSystem.run_reset.emit()
	_check(presentation.headlight.enabled, "night headlight on unoccupied vehicle")
	_check(_car.enter(_player), "enter before light state checks")
	_car._set_fuel(0.0)
	_car.take_damage(DamageInfo.new(_car.health - _resource.max_health * 0.25 + 1.0, DamageInfo.Source.COLLISION))
	_check(presentation.headlight.enabled and presentation.smoke.emitting, "night light survives empty tank and wreck condition; smoke starts")
	_check(_car.exit() and presentation.headlight.enabled and presentation.smoke.emitting, "unoccupied wreck still has night light and smoke")
	TimeSystem.total_minutes = GameClock.START_MINUTE
	TimeSystem.run_reset.emit()
	_check(not presentation.headlight.enabled, "daytime reset switches off headlight")
	TimeSystem.total_minutes = GameClock.NIGHT_END_HOUR * 60 - 1
	TimeSystem._minute_elapsed = 0.0
	TimeSystem.survival_seconds = 0.0
	TimeSystem._milestone_index = 0
	TimeSystem.run_reset.emit()
	_check(presentation.headlight.enabled, "night reset switches on headlight")
	TimeSystem.advance(GameClock.REAL_SECONDS_PER_GAME_MINUTE)
	_check(not presentation.headlight.enabled, "dawn signal switches off headlight")
	_check(_car.repair(_resource.max_health * 0.25) and not presentation.smoke.emitting, "repair stops wreck smoke")
	TimeSystem.total_minutes = 60
	TimeSystem.run_reset.emit()
	var light_bitmap := presentation.headlight.texture.get_image()
	_check(light_bitmap.get_pixel(0, light_bitmap.get_height() / 2).r > 0.9, "black source mask converted to emissive white")
	var beam_origin := presentation.headlight.global_position + Vector2(-presentation.headlight.texture.get_width() * 0.5, 0)
	var body_rect := _expected_body_rect(_resource.key)
	var nose := _car.to_global(body_rect.get_center() + Vector2(body_rect.size.x * 0.5, 0))
	_close(beam_origin.distance_to(nose), 0.0, "beam begins at vehicle nose")
	_host.remove_child(_car)
	_check(not presentation.headlight.enabled and not presentation.smoke.emitting, "vehicle exit stops light and emission")
	_host.add_child(_car)
	await _frames(2)
	_check(presentation.headlight.enabled, "vehicle tree reentry restores current night light")
	for field in saved_time:
		TimeSystem.set(field, saved_time[field])
	TimeSystem.run_reset.emit()

func _noise_timing() -> void:
	var bus := NoiseBus.new()
	_host.add_child(bus)
	var events: Array[Dictionary] = []
	bus.noise_emitted.connect(func(position, radius): events.append({"position": position, "radius": radius}))
	_check(_car.enter(_player), "enter before noise driving")
	_car.advance(0.2, 1.0, 0.0)
	_close(_car.motion.speed, 50.0, "exact forward noise threshold")
	_check(events.is_empty(), "threshold itself is silent")
	_car.motion.speed = _resource.forward.max_speed
	_car.advance(1.799, 1.0, 0.0)
	_check(events.is_empty(), "no early noise event")
	_car.advance(0.001, 1.0, 0.0)
	_check(events.size() == 1, "forward noise at two seconds")
	if not events.is_empty():
		_close(events[0].radius, 300.0, "noise radius")
		_check(events[0].position == _car.global_position, "noise belongs to vehicle position")
	_car.advance(4.0, 1.0, 0.0)
	_check(events.size() == 2, "large step evaluates one noise event")
	_car.motion.reset(0.0)
	_car.advance(0.01, 0.0, 0.0)
	_car.motion.speed = -150.0
	_car.advance(4.0, -1.0, 0.0)
	_check(events.size() == 2, "reverse driving does not emit forward noise")
	_car.motion.speed = _resource.forward.max_speed
	_car.advance(1.99, 1.0, 0.0)
	_check(events.size() == 3, "forward noise resumes immediately after an overdue reverse interval")
	_car.advance(0.01, 1.0, 0.0)
	_car.advance(1.989, 1.0, 0.0)
	_check(events.size() == 3, "overdue event rebases next interval")
	_car.advance(0.001, 1.0, 0.0)
	_check(events.size() == 4, "forward noise resumes at rebased deadline")

func _noise_clock_contract() -> void:
	var bus := NoiseBus.new()
	_host.add_child(bus)
	var events: Array[Dictionary] = []
	bus.noise_emitted.connect(func(position, radius): events.append({"position": position, "radius": radius}))
	_car.advance(10.0, 0.0, 0.0)
	_check(events.is_empty(), "parked world time stays silent")
	_check(_car.enter(_player), "enter after parked world interval")
	_car.advance(0.21, 1.0, 0.0)
	_close(_car.motion.speed, 52.5, "late start clears forward noise threshold")
	_check(events.size() == 1, "late start emits immediately at elapsed 10.21")
	if not events.is_empty():
		_close(events[0].radius, 300.0, "late start noise radius")
		_check(events[0].position == _car.global_position, "late start noise uses vehicle position")
	_car.motion.reset(0.0)
	_car.advance(1.8, 0.0, 0.0)
	_car.advance(0.21, 1.0, 0.0)
	_check(events.size() == 2, "low speed interval retains deadline at elapsed 12.22")
	_car.motion.reset(0.0)
	_car.advance(1.989, 0.0, 0.0)
	_check(events.size() == 2, "low speed remains silent before deadline")
	_car.motion.speed = 100.0
	_car.advance(0.001, 1.0, 0.0)
	_check(events.size() == 3, "short lateness retained deadline emits at elapsed 14.21")
	_car.advance(1.999, 1.0, 0.0)
	_check(events.size() == 3, "no event just before next deadline")
	_car.advance(0.001, 1.0, 0.0)
	_check(events.size() == 4, "split steps emit at elapsed 16.21")
	_car.advance(4.0, 1.0, 0.0)
	_check(events.size() == 5, "one event evaluation emits once across a long step")
	_car.advance(2.05, 1.0, 0.0)
	_check(events.size() == 6, "late evaluation emits at elapsed 22.26")
	_car.advance(1.96, 1.0, 0.0)
	_check(events.size() == 6, "late evaluation rebases deadline beyond elapsed 24.22")
	_car.advance(0.04, 1.0, 0.0)
	_check(events.size() == 7, "rebased deadline emits at elapsed 24.26")
	_car.advance(2.02, 1.0, 0.0)
	_check(events.size() == 8, "short lateness emits at elapsed 26.28")
	_car.advance(1.979, 1.0, 0.0)
	_check(events.size() == 8, "short lateness keeps prior cadence before elapsed 28.26")
	_car.advance(0.001, 1.0, 0.0)
	_check(events.size() == 9, "short lateness retains deadline at elapsed 28.26")
	_car.advance(2.04, 1.0, 0.0)
	_check(events.size() == 10, "lateness boundary emits at elapsed 30.30")
	_car.advance(1.96, 1.0, 0.0)
	_check(events.size() == 10, "lateness boundary rebases rather than retaining elapsed 32.26")
	_car.advance(0.04, 1.0, 0.0)
	_check(events.size() == 11, "lateness boundary resumes at elapsed 32.30")
	_car.process_mode = Node.PROCESS_MODE_DISABLED
	_car.advance(10.0, 1.0, 0.0)
	_check(events.size() == 11, "disabled vehicle cannot publish noise")
	_car.process_mode = Node.PROCESS_MODE_INHERIT
	_car.advance(1.999, 1.0, 0.0)
	_check(events.size() == 11, "disabled interval does not advance noise clock")
	_car.advance(0.001, 1.0, 0.0)
	_check(events.size() == 12, "resumed vehicle keeps remaining noise interval")
	get_tree().paused = true
	_car.advance(10.0, 1.0, 0.0)
	_check(events.size() == 12, "tree pause cannot publish noise")
	get_tree().paused = false
	_car.advance(1.999, 1.0, 0.0)
	_check(events.size() == 12, "tree pause keeps remaining noise interval")
	_car.advance(0.001, 1.0, 0.0)
	_check(events.size() == 13, "unpaused noise resumes at preserved deadline")

func _noise_service_contract() -> void:
	var entities := Node2D.new()
	_host.add_child(entities)
	var bus := NoiseBus.new()
	_host.add_child(bus)
	var events: Array[Vector2] = []
	bus.noise_emitted.connect(func(position, _radius): events.append(position))
	var spawner := VehicleSpawner.new()
	_host.add_child(spawner)
	spawner.set_physics_process(false)
	var grid := WorldGrid.new()
	grid.set_block(Vector2i(1, 1), WorldGrid.BlockType.ROAD_H)
	grid.set_block(Vector2i(2, 2), WorldGrid.BlockType.ROAD_V)
	_check(spawner.bind(entities, grid, Vector2.ZERO, 17), "bind shared vehicle noise world")
	spawner.advance(10.0)
	_check(spawner.spawn_initial(), "spawn after world clock already advanced")
	var vehicle: DrivableVehicle
	var other: DrivableVehicle
	for candidate in spawner.vehicles():
		candidate.set_physics_process(false)
		if candidate.resource.key == _resource.key:
			vehicle = candidate
		else:
			other = candidate
	vehicle.motion.speed = 52.5
	spawner.advance(0.21)
	_check(events == [vehicle.global_position], "new vehicle uses elapsed world time at first forward noise")
	vehicle.motion.speed = 0.0
	other.motion.speed = 52.5
	spawner.advance(1.799)
	_check(events.size() == 1, "switching vehicle preserves shared future deadline")
	spawner.advance(0.201)
	_check(events.size() == 2 and events.back() == other.global_position, "other vehicle emits at shared elapsed 12.21")
	vehicle.motion.speed = 52.5
	spawner.advance(2.0)
	_check(events.size() == 4 and events.slice(2).has(vehicle.global_position) \
		and events.slice(2).has(other.global_position), "one world event emits both eligible vehicle positions")
	vehicle.motion.speed = 0.0
	other.motion.speed = 0.0
	spawner.advance(1.8)
	_check(events.size() == 4, "both slow vehicles preserve world deadline")
	vehicle.motion.speed = 52.5
	spawner.advance(0.21)
	_check(events.size() == 5, "intermittent movement emits at elapsed 16.22")
	entities.process_mode = Node.PROCESS_MODE_DISABLED
	_check(spawner.can_process() and not entities.can_process(), "surface pause leaves service independently processable")
	spawner.advance(10.0)
	_check(events.size() == 5, "paused surface cannot publish noise")
	entities.process_mode = Node.PROCESS_MODE_INHERIT
	spawner.advance(1.989)
	_check(events.size() == 5, "surface pause preserves deadline before elapsed 18.21")
	spawner.advance(0.001)
	_check(events.size() == 6, "surface resume emits at preserved elapsed 18.21")
	spawner.process_mode = Node.PROCESS_MODE_DISABLED
	spawner.advance(10.0)
	_check(events.size() == 6, "disabled service cannot publish noise")
	spawner.process_mode = Node.PROCESS_MODE_INHERIT
	spawner.advance(1.999)
	_check(events.size() == 6, "service pause preserves future deadline")
	spawner.advance(0.001)
	_check(events.size() == 7, "service resume emits at preserved deadline")
	get_tree().paused = true
	spawner.advance(10.0)
	_check(events.size() == 7, "paused tree cannot publish shared noise")
	get_tree().paused = false
	spawner.advance(1.999)
	_check(events.size() == 7, "tree pause preserves shared deadline")
	spawner.advance(0.001)
	_check(events.size() == 8, "unpaused shared clock resumes remaining interval")
	for seconds in [-1.0, 0.0, NAN, INF]:
		spawner.advance(seconds)
	_check(events.size() == 8, "invalid time cannot publish shared noise")
	vehicle.take_damage(DamageInfo.new(vehicle.health, DamageInfo.Source.COLLISION))
	await _frames(3)
	spawner.advance(600.0)
	_check(spawner.vehicles().size() == 2, "replacement exists after same type respawn")
	for candidate in spawner.vehicles():
		candidate.set_physics_process(false)
		if candidate.resource.key == _resource.key:
			vehicle = candidate
	_check(events.size() == 8, "stationary replacement does not consume overdue noise deadline")
	vehicle.motion.speed = 52.5
	spawner.advance(0.01)
	_check(events.size() == 9 and events.back() == vehicle.global_position, "replacement inherits overdue world noise deadline")
	bus.noise_emitted.connect(func(_position, _radius): spawner.advance(2.0))
	spawner.advance(2.0)
	_check(events.size() == 10, "noise notification cannot reenter world clock advance")
	vehicle.advance(2.0, 0.0, 0.0)
	_check(events.size() == 10, "managed vehicle does not advance an independent noise deadline")

func _noise_isolation() -> void:
	var outer_bus := NoiseBus.new()
	_host.add_child(outer_bus)
	var nested := Node2D.new()
	_host.add_child(nested)
	var inner_bus := NoiseBus.new()
	nested.add_child(inner_bus)
	var outer_events := [0]
	var inner_events := [0]
	outer_bus.noise_emitted.connect(func(_position, _radius): outer_events[0] += 1)
	inner_bus.noise_emitted.connect(func(_position, _radius): inner_events[0] += 1)
	_car.reparent(nested)
	_check(_car.enter(_player), "same independent host permits reentry")
	_car.motion.speed = _resource.forward.max_speed
	_car.advance(2.0, 1.0, 0.0)
	_check(inner_events[0] == 1 and outer_events[0] == 0, "nearest owning world receives vehicle noise")
	_car.exit()
	_car.motion.speed = _resource.forward.max_speed
	_car.advance(0.02, 0.0, 0.0)
	_car.motion.speed = _resource.forward.max_speed
	_car.advance(0.02, 0.0, 0.0)
	_check(inner_events[0] == 1, "unoccupied short coasting retains cadence")
	_car._advance_noise(1.96)
	_check(inner_events[0] == 2 and outer_events[0] == 0, "unoccupied forward coasting emits noise")
	_car.queue_free()
	await _frames(2)
	_check(inner_events[0] == 2, "vehicle removal stops noise")

func _explosion_effect() -> void:
	var bystander := _make_creature("wolf")
	var neighbour_health := bystander.status.health
	var hud := _make_hud(_player)
	_check(_car.enter(_player), "enter before impact presentation")
	await _prime_speed_sample(150.0)
	var wall := _make_wall()
	await _hit_body(wall, 150.0, ^"Body")
	var sounds: Array[AudioStreamPlayer2D] = []
	for child in _host.get_children():
		if child is AudioStreamPlayer2D and child.name.begins_with("VehicleSound"):
			sounds.append(child)
	_check(sounds.size() == 1 and sounds[0].playing and not sounds[0].stream.loop, "real wall contact starts one one-shot impact sound")
	var notification := [false]
	_car.destroyed.connect(func(_vehicle): notification[0] = not hud.visible and not _player.is_driving())
	_car.take_damage(DamageInfo.new(_car.health, DamageInfo.Source.BULLET))
	var effect: VehicleExplosion
	for child in _host.get_children():
		if child is VehicleExplosion:
			effect = child
	_check(effect != null and notification[0], "explosion published and driver/HUD detached before destroyed notification")
	if effect == null:
		return
	effect.set_process(false)
	_check(effect.global_position == _car.global_position, "explosion retains world position")
	_check(effect.audio != null and effect.audio.playing and not effect.audio.stream.loop, "explosion audio lives outside deleted vehicle")
	_close(bystander.status.health, neighbour_health, "explosion has no area damage")
	effect.advance(0.49)
	_check(effect.light.enabled and effect.flash.visible, "flash light visible before half second")
	effect.advance(0.01)
	_check(not effect.light.enabled, "flash light ends at half second")
	await _frames(2)
	_check(not is_instance_valid(_car) and is_instance_valid(effect) and is_instance_valid(effect.audio), "short effect and one-shot audio survive actual car free")
	effect.advance(2.5)
	_check(effect.is_queued_for_deletion(), "all explosion visuals expire after three seconds")
	await _frames(2)
	_check(not is_instance_valid(effect), "no searchable wreck remains")
	_close(bystander.status.health, neighbour_health, "effect lifetime does not damage surroundings")

func _make_vehicle_spawner(map_seed: int, grid: WorldGrid = null) -> VehicleSpawner:
	if grid == null:
		grid = WorldGrid.new()
		grid.set_block(Vector2i(1, 2), WorldGrid.BlockType.ROAD_H)
		grid.set_block(Vector2i(2, 1), WorldGrid.BlockType.ROAD_V)
		grid.set_block(Vector2i(5, 4), WorldGrid.BlockType.ROAD_CROSS)
		grid.set_block(Vector2i(6, 4), WorldGrid.BlockType.ROAD_H_UP)
		grid.set_block(Vector2i(7, 3), WorldGrid.BlockType.GAS_STATION_H)
	var spawner := VehicleSpawner.new()
	_host.add_child(spawner)
	spawner.set_physics_process(false)
	_check(spawner.bind(_host, grid, Vector2(130, 270), map_seed), "bind translated map")
	spawner.set_player(_player)
	return spawner

func _check_road_vehicle(vehicle: DrivableVehicle, grid: WorldGrid, origin: Vector2) -> void:
	var local := vehicle.global_position - origin
	var block := Vector2i(floori(local.x / WorldGrid.BLOCK_PX), floori(local.y / WorldGrid.BLOCK_PX))
	var block_type := grid.get_block(block)
	_check(block_type in [WorldGrid.BlockType.ROAD_H, WorldGrid.BlockType.ROAD_V], "only straight roads")
	var horizontal := block_type == WorldGrid.BlockType.ROAD_H
	var offset := local - WorldGrid.block_origin_px(block)
	var across := offset.y if horizontal else offset.x
	var along := offset.x if horizontal else offset.y
	var bounds: Rect2 = vehicle.global_transform * _expected_body_rect(vehicle.resource.key)
	bounds.position -= origin + WorldGrid.block_origin_px(block)
	_check((bounds.position.y if horizontal else bounds.position.x) >= 420.0 \
		and (bounds.end.y if horizontal else bounds.end.x) <= 660.0, "whole body inside road pavement")
	_check(along >= 100.0 and along <= 900.0, "longitudinal road placement range")
	_close(absf(sin(vehicle.global_rotation if horizontal else vehicle.global_rotation - PI * 0.5)), 0.0, "heading follows road")
	_check(vehicle.fuel in vehicle.resource.spawn_fuel_choices, "spawn fuel is a configured choice")
	_check(vehicle.resource.max_health - vehicle.health in vehicle.resource.spawn_damage_choices, "spawn damage is a configured choice")
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = (vehicle.get_node(^"Body") as CollisionShape2D).shape
	query.transform = (vehicle.get_node(^"Body") as CollisionShape2D).global_transform
	query.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.ENEMY | PhysicsLayers.PLAYER
	query.exclude = [vehicle.get_rid()]
	_check(vehicle.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty(), "spawn does not overlap collidable bodies")

func _road_generation(map_seed: int) -> void:
	var spawner := _make_vehicle_spawner(map_seed)
	_check(spawner.spawn_initial() and spawner.vehicles().size() == 2, "one vehicle of each type")
	_check(spawner.spawn_initial() and spawner.vehicles().size() == 2, "initial spawn is idempotent")
	await _frames(3)
	for vehicle in spawner.vehicles():
		_check(vehicle.spawn_id == vehicle.resource.key, "stable type-specific spawn identity")
		_check_road_vehicle(vehicle, spawner._grid, spawner._origin)
	var first := spawner.to_dict()
	for vehicle in spawner.vehicles():
		vehicle.queue_free()
	spawner.queue_free()
	await _frames(3)
	for index in range(40):
		randf()
	var repeated := _make_vehicle_spawner(map_seed)
	_check(repeated.spawn_initial(), "repeat same map seed")
	_check(repeated.to_dict() == first, "isolated random stream reproduces every state field")
	var state := repeated.to_dict()
	state.entries[0].vehicle.health = 0.0
	_check(repeated.to_dict().entries[0].vehicle.health > 0.0, "snapshot owns independent dictionaries")

func _respawn() -> void:
	var spawner := _make_vehicle_spawner(17)
	_check(spawner.spawn_initial(), "initial spawn before destruction")
	var vehicle: DrivableVehicle
	var survivor: DrivableVehicle
	for candidate in spawner.vehicles():
		if candidate.resource.key == _resource.key:
			vehicle = candidate
		else:
			survivor = candidate
	var old_id := vehicle.get_instance_id()
	vehicle.take_damage(DamageInfo.new(vehicle.health, DamageInfo.Source.COLLISION, _player))
	_check(spawner.vehicles() == [survivor], "only destroyed type is removed")
	for entry in spawner.to_dict().entries:
		if entry.type == String(_resource.key):
			_check(entry.vehicle.is_empty() and entry.waiting and entry.respawn_remaining == 600.0, "persistent pending respawn starts at 600 seconds")
	await _frames(3)
	spawner.advance(599.999)
	_check(spawner.vehicles() == [survivor], "no respawn before deadline")
	var pending := spawner.to_dict()
	spawner.advance(-1.0)
	spawner.advance(NAN)
	spawner.advance(INF)
	_check(spawner.to_dict() == pending, "invalid time preserves pending state")
	_check(not spawner.spawn_initial() and spawner.to_dict() == pending, "initial call cannot bypass respawn delay")
	get_tree().paused = true
	spawner.advance(600.0)
	get_tree().paused = false
	_check(spawner.to_dict() == pending, "paused world does not advance vehicle timers")
	spawner.advance(0.001)
	_check(spawner.vehicles().size() == 2 and spawner.vehicles().has(survivor), "deadline respawns only its own type")
	await _frames(3)
	for candidate in spawner.vehicles():
		if candidate != survivor:
			_check(candidate.resource == _resource and candidate.spawn_id == _resource.key \
				and candidate.get_instance_id() != old_id, "replacement keeps type and birth identity")
			_check_road_vehicle(candidate, spawner._grid, spawner._origin)
	spawner.advance(1200.0)
	_check(spawner.vehicles().size() == 2, "live vehicle never starts another timer")

func _surface_respawn_pause() -> void:
	var entities := Node2D.new()
	_host.add_child(entities)
	var spawner := VehicleSpawner.new()
	_host.add_child(spawner)
	spawner.set_physics_process(false)
	var grid := WorldGrid.new()
	grid.set_block(Vector2i(1, 1), WorldGrid.BlockType.ROAD_H)
	grid.set_block(Vector2i(2, 2), WorldGrid.BlockType.ROAD_V)
	_check(spawner.bind(entities, grid, Vector2.ZERO, 17), "bind surface entity branch")
	_check(spawner.spawn_initial(), "spawn vehicles before surface pause")
	for vehicle in spawner.vehicles():
		vehicle.set_physics_process(false)
		if vehicle.resource.key == _resource.key:
			vehicle.take_damage(DamageInfo.new(vehicle.health, DamageInfo.Source.COLLISION))
	await _frames(3)
	spawner.advance(10.0)
	var pending := spawner.to_dict()
	var mode := entities.process_mode
	entities.process_mode = Node.PROCESS_MODE_DISABLED
	_check(not entities.can_process() and spawner.can_process(), "surface paused while service still receives callbacks")
	spawner.advance(599.0)
	spawner.advance(600.0)
	_check(spawner.to_dict() == pending, "surface pause preserves remaining time random state and live vehicles")
	_check(not spawner.spawn_initial() and spawner.to_dict() == pending, "surface pause also blocks explicit spawn")
	entities.process_mode = mode
	spawner.advance(589.999)
	_check(spawner.vehicles().size() == 1, "resumed surface continues exact remaining timer")
	spawner.advance(0.001)
	_check(spawner.vehicles().size() == 2, "resumed surface respawns at remaining deadline")
	var replacements := 0
	for vehicle in spawner.vehicles():
		if vehicle.resource.key == _resource.key:
			replacements += 1
	_check(replacements == 1, "surface resume keeps replacement type")

func _blocked_road() -> void:
	var grid := WorldGrid.new()
	grid.set_block(Vector2i(1, 1), WorldGrid.BlockType.ROAD_H)
	var wall := _make_wall()
	var shape := wall.get_node(^"Body") as CollisionShape2D
	(shape.shape as RectangleShape2D).size = Vector2.ONE * WorldGrid.BLOCK_PX
	wall.position = Vector2(130, 270) + WorldGrid.block_origin_px(Vector2i(1, 1)) + Vector2.ONE * WorldGrid.BLOCK_PX * 0.5
	await _frames(3)
	var spawner := _make_vehicle_spawner(19, grid)
	_check(not spawner.spawn_initial() and spawner.vehicles().is_empty(), "blocked road rejects both spawn placements")
	for entry in spawner.to_dict().entries:
		_check(entry.waiting and entry.respawn_remaining == 0.0, "blocked initial spawn remains pending")
	wall.queue_free()
	await _frames(3)
	spawner.advance(0.99)
	_check(spawner.vehicles().is_empty(), "blocked placement retry is rate limited")
	spawner.advance(0.02)
	_check(spawner.vehicles().size() == 2, "cleared road resumes spawning")
	await _frames(3)
	for vehicle in spawner.vehicles():
		_check_road_vehicle(vehicle, grid, spawner._origin)

func _spawner_rebinding() -> void:
	var spawner := _make_vehicle_spawner(23)
	var events: Array[VehicleResource] = []
	spawner.driven.connect(func(type: VehicleResource): events.append(type))
	_check(spawner.spawn_initial(), "spawn before input rebinding")
	var vehicle := spawner.vehicles()[0]
	_player.global_position = vehicle.global_position
	_check(vehicle.enter(_player) and vehicle.accepts_driving_input(), "initial binding receives input")
	_check(events == [vehicle.resource], "spawner forwards driven event once")
	var other := load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(other)
	other.set_physics_process(false)
	other.status.set_physics_process(false)
	spawner.set_player(other)
	_check(not vehicle.accepts_driving_input(), "old driver stops reading rebound input")
	for candidate in spawner.vehicles():
		_check(candidate.input_player == other, "all live types rebind")
	spawner.set_player(null)
	_check(not vehicle.accepts_driving_input(), "unbind stops vehicle input")
	spawner.set_player(_player)
	_check(vehicle.accepts_driving_input(), "rebind original driver resumes input")
	var foreign := Node2D.new()
	get_tree().root.add_child(foreign)
	var outsider := load("res://character/player/player.tscn").instantiate() as Player
	foreign.add_child(outsider)
	spawner.set_player(outsider)
	_check(vehicle.input_player == null, "foreign world player is rejected")
	foreign.queue_free()
	await _frames(3)
	_check(vehicle.exit(), "unbind and foreign binding still allow explicit exit")

func _spawner_guards() -> void:
	var spawner := VehicleSpawner.new()
	_host.add_child(spawner)
	spawner.set_physics_process(false)
	_check(not spawner.bind(_host, null, Vector2.ZERO, 29), "null grid rejected")
	_check(not spawner.bind(_host, WorldGrid.new(), Vector2(INF, 0), 29), "nonfinite origin rejected")
	spawner.types = [_resource, _resource]
	_check(not spawner.bind(_host, WorldGrid.new(), Vector2.ZERO, 29), "duplicate type keys rejected")
	spawner.types = [_resource]
	var grid := WorldGrid.new()
	grid.set_block(Vector2i(1, 2), WorldGrid.BlockType.ROAD_H)
	_check(spawner.bind(_host, grid, Vector2.ZERO, 29), "valid binding remains possible after rejected calls")
	_check(not spawner.bind(_host, grid, Vector2.ZERO, 29), "live binding cannot be overwritten")
	var seen := []
	spawner.vehicle_spawned.connect(func(vehicle: DrivableVehicle):
		seen.append(vehicle)
		_check(spawner.vehicles().has(vehicle), "spawn event observes registered vehicle")
		_check(not spawner.spawn_initial(), "spawn observer cannot reenter initial mutation")
		spawner.advance(600.0))
	_check(spawner.spawn_initial() and seen.size() == 1, "reentrant observer causes no duplicate")
	spawner.queue_free()
	spawner.advance(600.0)
	_check(seen.size() == 1, "queued spawner cannot create vehicles")
	var interrupted := _make_vehicle_spawner(31)
	var published := []
	interrupted.vehicle_spawned.connect(func(vehicle: DrivableVehicle):
		published.append(vehicle)
		interrupted.queue_free())
	_check(not interrupted.spawn_initial() and published.size() == 1, "queued spawn observer stops remaining type creation")
	await _frames(3)
	_check(published[0].input_player == null, "removed spawner clears retained vehicle input")

func _world_vehicles() -> void:
	var config := get_tree().root.get_node("GameConfig")
	var saved_seed: int = config.map_seed
	var saved_level: int = config.level
	config.map_seed = 3 if _resource.key == &"volga" else 1
	config.level = 0
	var world := load("res://world.tscn").instantiate() as GameWorld
	get_tree().root.add_child(world)
	for frame in range(20):
		await _frames(1)
		if world.is_world_ready:
			break
	_check(world.is_world_ready and world.vehicle_spawner != null, "actual world starts vehicle service")
	_check(world.vehicle_spawner.vehicles().size() == 2, "actual map has exactly both vehicles")
	for vehicle in world.vehicle_spawner.vehicles():
		_check(vehicle.get_parent() == world.entities and vehicle.input_player == world.player, "vehicles live in entities with current input player")
		_check_road_vehicle(vehicle, world.ground.grid, world.ground.to_global(Vector2.ZERO))
	var actor := load("res://character/player/player.tscn").instantiate() as Player
	world.entities.add_child(actor)
	world.bind_player(actor)
	for vehicle in world.vehicle_spawner.vehicles():
		_check(vehicle.input_player == actor, "actual bind_player updates both types")
	world.bind_player(null)
	for vehicle in world.vehicle_spawner.vehicles():
		_check(vehicle.input_player == null, "actual unbind clears both types")
	world.queue_free()
	await _frames(3)
	config.map_seed = saved_seed
	config.level = saved_level

func _lethal_obstacle() -> void:
	_check(_car.enter(_player), "enter before lethal collision")
	_car.take_damage(DamageInfo.new(_car.health - 15.0, DamageInfo.Source.COLLISION, _player))
	var body := load("res://environment/objects/obst_fence_v.tscn").instantiate() as StaticBody2D
	_host.add_child(body)
	VehicleObstacle.install(body)
	await _hit_body(body, 150.0, ^"Shape")
	_check(body.is_queued_for_deletion() and _car.is_queued_for_deletion(), "fatal impact destroys both vehicle and obstacle")
	_check(_player.status.health == 0.0 and not _player.is_driving(), "fatal impact follows normal driver death")

func _creature_passage() -> void:
	_check(_car.enter(_player), "enter before passage")
	var body := _make_creature("zed_army")
	await _hit_body(body, 150.0, ^"CollisionShape2D")
	var hp := body.status.health
	var start := _car.global_position.x
	for index in range(5):
		await get_tree().physics_frame
		_car._physics_process(0.0)
	_check(_car.global_position.x > start + 1.0, "car continues through surviving creature")
	_close(body.status.health, hp, "passage does not cause repeated damage")
	_car.global_position += Vector2(200, 0)
	_car.motion.reset(0.0)
	await get_tree().physics_frame
	_car._physics_process(0.0)
	_check(not _car.get_collision_exceptions().has(body), "passing fully clears collision exception car=%s creature=%s" % [_car.global_position, body.global_position])

func _vehicle_damage_sources() -> void:
	_bind_test_world(_host)
	for source in [DamageInfo.Source.ZOMBIE, DamageInfo.Source.TRAP,
			DamageInfo.Source.FIRE, DamageInfo.Source.ACID]:
		var hp := _car.health
		_car.take_damage(DamageInfo.new(10.0, source, _player))
		_close(_car.health, hp, "unsupported damage source does not damage car")
	var other_world := Node2D.new()
	other_world.add_to_group(&"game_world")
	_host.add_child(other_world)
	_bind_test_world(other_world)
	var attacker := Node2D.new()
	other_world.add_child(attacker)
	for source in [DamageInfo.Source.BULLET, DamageInfo.Source.MELEE, DamageInfo.Source.COLLISION]:
		var hp := _car.health
		_car.take_damage(DamageInfo.new(10.0, source, attacker))
		_close(_car.health, hp, "foreign world cannot damage car")
		_car.take_damage(DamageInfo.new(10.0, source, _player))
		_close(_car.health, hp - 10.0, "same world supported source applies")

func _obstacle_structures() -> void:
	_bind_test_world(_host)
	var root := Node2D.new()
	_host.add_child(root)
	for scene in ["obst_fence_h", "obst_fence_v", "trash_container_h", "trash_container_v",
			"lavka_h", "lavka_v", "barricade_h", "barricade_v"]:
		root.add_child(load("res://environment/objects/%s.tscn" % scene).instantiate())
	_check(VehicleObstacle.install(root) == 8, "all obstacle scenes registered")
	_check(VehicleObstacle.install(root) == 8, "registration is idempotent")
	for body in root.get_children():
		var components := 0
		for child in body.get_children():
			components += int(child is StructureHealth)
		_check(body is DestructibleStructure and components == 1, "one shared health component per obstacle")
		_check(body.is_in_group(&"structure") and VehicleObstacle.is_crushable(body), "shared projectile and collision target")
		_check(ProjectileHit.resolve(body, PhysicsLayers.ENEMY) == body, "projectile resolves world obstacle")
		var hp: float = body.structure_health.health
		ProjectileHit.deliver(body, DamageInfo.new(10.0, DamageInfo.Source.BULLET, _player))
		var loss := 5.0 if "barricade" in body.scene_file_path else 10.0
		_close(body.structure_health.health, hp - loss, "projectile applies component multiplier")

func _obstacle_collision(scene: String, speed: float, crushed: bool) -> void:
	_check(_car.enter(_player), "enter before obstacle collision")
	var body := load("res://environment/objects/%s.tscn" % scene).instantiate() as StaticBody2D
	_host.add_child(body)
	_check(VehicleObstacle.install(body) == 1, "obstacle registration")
	await _hit_body(body, speed, ^"Shape")
	_close(_car.health, _resource.max_health - (15.0 if crushed else 0.0), "obstacle vehicle damage")
	_check(body.is_queued_for_deletion() == crushed, "obstacle destruction condition")
	_check_collision_sound("fence" if scene.begins_with("obst_fence") else "hard", crushed)
	if crushed:
		_check(not body.visible, "destroyed obstacle immediately disappears")
		_close(_car.motion.speed, speed, "destroyed obstacle does not leave phantom blocking velocity")
	else:
		_close(_car.motion.speed, absf(speed) * 0.1, "intact obstacle rebounds with friction")

func _unoccupied_collision() -> void:
	var body := load("res://environment/objects/obst_fence_v.tscn").instantiate() as StaticBody2D
	_host.add_child(body)
	VehicleObstacle.install(body)
	await _hit_body(body, 150.0, ^"Shape")
	_close(_car.health, _resource.max_health - 15.0, "coasting car still damages obstacle")
	_check(body.is_queued_for_deletion(), "unoccupied coasting car crushes obstacle")

func _hard_collision(speed: float, another_car: bool) -> void:
	_check(_car.enter(_player), "enter before hard collision")
	await _prime_speed_sample(speed)
	var body: PhysicsBody2D
	if another_car:
		body = load("res://vehicle/drivable_vehicle.tscn").instantiate()
		body.configure(load("res://vehicle/res/volga.tres"), {"health": 550.0, "fuel": 100.0})
		_host.add_child(body)
		body.set_physics_process(false)
	else:
		body = _make_wall()
	await _hit_body(body, speed, ^"Body")
	var expected_damage := 30.0 if (absf(speed) > 100.0 if another_car else speed > 100.0) else 0.0
	_close(_car.health, _resource.max_health - expected_damage, "hard collision threshold and direction")
	_check_collision_sound("hard", expected_damage > 0.0)
	_close(_car.motion.speed, absf(speed) * 0.1, "hard collision retains friction reduced rebound speed")
	if another_car:
		_close(body.health, 550.0, "stationary other car not charged as active collider")

func _contact_once() -> void:
	_check(_car.enter(_player), "enter before repeated contact")
	await _prime_speed_sample(150.0)
	var body := _make_wall()
	await _hit_body(body, 150.0, ^"Body")
	for index in range(4):
		_car.motion.speed = 150.0
		_car.motion.travel_direction = 0.0
		await get_tree().physics_frame
		_car._physics_process(0.0)
	_close(_car.health, _resource.max_health - 30.0, "same contact charged once")
	_car.global_position -= Vector2(100, 0)
	_car.motion.reset(0.0)
	await get_tree().physics_frame
	_car._physics_process(0.0)
	await _hit_body(body, 150.0, ^"Body")
	_close(_car.health, _resource.max_health - 60.0, "separated contact charges again")

func _prime_speed_sample(speed: float) -> void:
	var position_before := _car.global_position
	_car.motion.reset(0.0)
	_car.motion.speed = speed + signf(speed) * 20.0
	await get_tree().physics_frame
	_car._physics_process(0.1)
	_close(_car.motion.speed, speed, "sampling step coasts to independent speed fixture")
	_car.global_position = position_before
	_car.motion.reset(0.0)

func _solid_sample_contract(previous: float, current: float, damage: float) -> void:
	_check(_car.enter(_player), "enter before sampled collision")
	await _prime_speed_sample(previous)
	var wall := _make_wall()
	await _hit_body(wall, current, ^"Body")
	_close(_car.health, _expected.health - damage, "hard damage reads prior signed sample")

func _solid_obstacle_sample_contract(scene: String, speed: float) -> void:
	_check(_car.enter(_player), "enter before intact obstacle sample")
	await _prime_speed_sample(150.0)
	var body := load("res://environment/objects/%s.tscn" % scene).instantiate() as StaticBody2D
	_host.add_child(body)
	_check(VehicleObstacle.install(body) == 1, "install sampled obstacle")
	await _hit_body(body, speed, ^"Shape")
	_close(_car.health, _expected.health - 30.0, "intact obstacle uses previous hard collision sample")
	_check(not body.is_queued_for_deletion(), "sampled hard collision preserves low speed or reverse obstacle")
	_close(_car.motion.speed, absf(speed) * 0.1, "intact sampled obstacle rebounds")
	_check_collision_sound("hard", true)

func _solid_sample_interval() -> void:
	_check(_car.enter(_player), "enter before sampling interval")
	await _prime_speed_sample(100.0)
	_car.motion.speed = 169.8
	_car._physics_process(0.099)
	_close(_car.motion.speed, 150.0, "before boundary fixture has new speed")
	var wall := _make_wall()
	await _hit_body(wall, 150.0, ^"Body")
	_close(_car.health, _expected.health, "sample remains old before one tenth second")
	_car.global_position -= Vector2(100, 0)
	_car.motion.reset(0.0)
	_car.motion.speed = 150.2
	await get_tree().physics_frame
	_car._physics_process(0.001)
	_close(_car.motion.speed, 150.0, "boundary fixture coasts to new sample")
	await _hit_body(wall, 100.0, ^"Body")
	_close(_car.health, _expected.health - 30.0, "exact one tenth second updates sample")

func _solid_sample_after_bounce() -> void:
	_check(_car.enter(_player), "enter before post collision sampling")
	await _prime_speed_sample(150.0)
	var wall := _make_wall()
	Input.action_press(&"move_up")
	await _hit_body(wall, _expected.top_speed, ^"Body", 0.1)
	Input.action_release(&"move_up")
	_close(_car.health, _expected.health - 30.0, "collision settles using old sample at boundary")
	_close(_car.motion.speed, _expected.top_speed * 0.1, "sample boundary follows rebound")
	_car.global_position -= Vector2(100, 0)
	_car.motion.reset(0.0)
	await get_tree().physics_frame
	_car._physics_process(0.0)
	await _hit_body(wall, 150.0, ^"Body")
	_close(_car.health, _expected.health - 30.0, "next collision reads rebound sample rather than incoming speed")

func _solid_bounce_contract(backwards: bool) -> void:
	_check(_car.enter(_player), "enter before solid rebound")
	var speed: float = -150.0 if backwards else _expected.top_speed
	var wall := _make_wall()
	await _hit_body(wall, speed, ^"Body")
	_close(_car.motion.speed, absf(speed) * 0.1, "solid rebound makes speed positive and retains ten percent")
	_close(angle_difference(_car.motion.heading, 0.0), 0.0, "solid rebound preserves car heading")
	_close(angle_difference(_car.motion.travel_direction, 0.0 if backwards else PI), 0.0, "solid rebound reflects movement axis")
	_check(_car.velocity.is_equal_approx(Vector2(-speed * 0.1, 0.0)), "solid rebound updates actual velocity")

func _solid_shared_sample_contract() -> void:
	_bind_test_world(_host)
	var entities := Node2D.new()
	_host.add_child(entities)
	var spawner := VehicleSpawner.new()
	_host.add_child(spawner)
	spawner.set_physics_process(false)
	var grid := WorldGrid.new()
	grid.set_block(Vector2i(1, 1), WorldGrid.BlockType.ROAD_H)
	grid.set_block(Vector2i(2, 2), WorldGrid.BlockType.ROAD_V)
	_check(spawner.bind(entities, grid, Vector2.ZERO, 17), "bind shared sampling world")
	_check(spawner.spawn_initial(), "spawn both sampled vehicle types")
	var cars := spawner.vehicles()
	_check(cars.size() == 2, "both vehicle types participate in shared sample")
	for index in range(cars.size()):
		var vehicle := cars[index]
		vehicle.set_physics_process(false)
		vehicle.repair(vehicle.resource.max_health)
		vehicle.refuel(vehicle.resource.max_fuel)
		var actor := _player
		if index > 0:
			actor = load("res://character/player/player.tscn").instantiate()
			_host.add_child(actor)
			actor.set_physics_process(false)
			actor.status.set_physics_process(false)
		actor.global_position = vehicle.global_position
		_check(vehicle.enter(actor), "each sample belongs to its own driver")
		vehicle.motion.speed = 150.0
	spawner.advance(0.1)
	await _shared_sample_damage(cars, 100.0, 30.0)
	for vehicle in cars:
		vehicle.motion.speed = 100.0
	spawner.advance(0.099)
	entities.process_mode = Node.PROCESS_MODE_DISABLED
	spawner.advance(10.0)
	entities.process_mode = Node.PROCESS_MODE_INHERIT
	await _shared_sample_damage(cars, 100.0, 30.0)
	for vehicle in cars:
		vehicle.motion.speed = 100.0
	spawner.advance(0.001)
	for vehicle in cars:
		vehicle.motion.speed = 150.0
	spawner.process_mode = Node.PROCESS_MODE_DISABLED
	spawner.advance(10.0)
	spawner.process_mode = Node.PROCESS_MODE_INHERIT
	get_tree().paused = true
	spawner.advance(10.0)
	get_tree().paused = false
	await _shared_sample_damage(cars, 150.0, 0.0)
	for vehicle in cars:
		vehicle.motion.speed = 150.0
	spawner.advance(0.1)
	await _shared_sample_damage(cars, 100.0, 30.0)

func _shared_sample_damage(cars: Array[DrivableVehicle], speed: float, damage: float) -> void:
	var fixture_car := _car
	var fixture_resource := _resource
	for vehicle in cars:
		_car = vehicle
		_resource = vehicle.resource
		var health_before := vehicle.health
		var wall := _make_wall()
		await _hit_body(wall, speed, ^"Body")
		_close(vehicle.health, health_before - damage, "shared world sample governs each driver independently")
		wall.queue_free()
		await _frames(2)
	_car = fixture_car
	_resource = fixture_resource

func _solid_parked_sample_contract() -> void:
	_car._physics_process(10.0)
	_check(_car.enter(_player), "enter after unsampled parked interval")
	_car.motion.speed = 150.2
	_car._physics_process(0.001)
	_close(_car.motion.speed, 150.0, "parked deadline fixture has forward sample")
	var wall := _make_wall()
	await _hit_body(wall, 100.0, ^"Body")
	_close(_car.health, _expected.health - 30.0, "first driven step consumes overdue sample deadline")

func _solid_oblique_contract(degrees: float) -> void:
	_check(_car.enter(_player), "enter before oblique wall")
	var wall := _make_wall()
	(wall.get_node(^"Body").shape as RectangleShape2D).size = Vector2(20, 1000)
	var angle := deg_to_rad(degrees)
	var rect := _expected_body_rect(_resource.key)
	wall.global_position = _car.global_position + rect.get_center().rotated(angle) \
		+ Vector2((rect.size.x + rect.size.y) * 0.5 / sqrt(2.0) + 10.1, 0.0)
	_car.motion.reset(angle)
	_car.motion.speed = _expected.top_speed
	await _frames(2)
	await get_tree().physics_frame
	_car._physics_process(0.0)
	_check(_car.get_slide_collision_count() > 0, "oblique wall is a real solid collision")
	_close(_car.motion.speed, _expected.top_speed * 0.1, "oblique rebound applies friction exactly once")
	_close(_car.motion.heading, angle, "oblique rebound preserves car heading")
	var expected_velocity: Vector2 = Vector2(-1.0, signf(degrees)) * (_expected.top_speed * 0.1 / sqrt(2.0))
	_check(_car.motion.velocity.is_equal_approx(expected_velocity), "oblique movement reflects across wall normal")

func _creature_collision(key: String, speed: float, occupied: bool) -> void:
	if occupied:
		_check(_car.enter(_player), "enter before creature collision")
	var body := _make_creature(key)
	var hp := body.status.health
	await _hit_body(body, speed, ^"CollisionShape2D")
	var hit := occupied and absf(speed) > 75.0 and key != "zed_tank"
	var tank_contact := key == "zed_tank"
	_check_collision_sound("hard" if tank_contact else "body", hit or tank_contact)
	_close(body.status.health, maxf(0.0, hp - (40.0 if hit else 0.0)), "creature collision health")
	_close(_car.health, _resource.max_health - (25.0 if tank_contact else (5.0 if hit and key != "rabbit" else 0.0)), "creature vehicle damage")
	if hit:
		var loss := 50.0 if key == "rabbit" else 125.0
		_close(_car.motion.speed, clampf(speed - loss, -(150.0 if speed < 0.0 else _expected.top_speed),
			150.0 if speed < 0.0 else _expected.top_speed), "ram subtracts signed speed within the active drive limit")
	else:
		_close(_car.motion.speed, absf(speed) * 0.1, "non-rammed creature remains solid and rebounds")

func _creature_speed_contract(key: String, speed: float, expected_after: float) -> void:
	_check(_car.enter(_player), "enter before signed creature speed change")
	var body := _make_creature(key)
	var health := body.status.health
	await _hit_body(body, speed, ^"CollisionShape2D")
	_close(body.status.health, maxf(0.0, health - 40.0), "actual ram delivers target damage")
	_close(_car.health, _expected.health - (0.0 if key == "rabbit" else 5.0), "actual ram delivers vehicle damage")
	_close(_car.motion.speed, expected_after, "ram subtracts from signed speed and clamps current maximum")
	_close(_car.motion.velocity.x, expected_after, "post-contact velocity retains motion axis with signed speed")
	_close(_car.motion.velocity.y, 0.0, "straight ram does not create lateral velocity")

func _check_collision_sound(kind: String, expected_sound: bool) -> void:
	var candidates: Array[AudioStream]
	match kind:
		"fence": candidates = [load("res://asset/media/effect/fence_destroy_1.ogg"), load("res://asset/media/effect/fence_destroy_2.ogg")]
		"body": candidates = [load("res://asset/media/effect/body_1.ogg"), load("res://asset/media/effect/body_2.ogg")]
		_: candidates = [load("res://asset/media/car/car_crash_1.ogg"), load("res://asset/media/car/car_crash_2.ogg"), load("res://asset/media/car/car_crash_3.ogg")]
	var count := 0
	for child in _host.get_children():
		if child is AudioStreamPlayer2D:
			count += 1
			var matching := false
			for candidate in candidates:
				matching = matching or is_equal_approx(child.stream.get_length(), candidate.get_length())
			_check(matching and not child.stream.loop and child.playing, "impact sound matches collision target and plays once")
			if kind == "body":
				_close(child.volume_db, -5.0, "body impact volume")
	_check(count == int(expected_sound), "impact sound only on effective collision")

func _creature_separation() -> void:
	_check(_car.enter(_player), "enter before surviving creature contact")
	var body := _make_creature("zed_army")
	await _hit_body(body, 150.0, ^"CollisionShape2D")
	_check(_car.get_collision_exceptions().has(body), "survivor temporarily allows vehicle passage")
	var hp := body.status.health
	_car._physics_process(0.0)
	_close(body.status.health, hp, "continued contact does not hit survivor again")
	_car.global_position -= Vector2(100, 0)
	_car.motion.reset(0.0)
	await get_tree().physics_frame
	_car._physics_process(0.0)
	_check(not _car.get_collision_exceptions().has(body), "separation restores normal collision")
	await _hit_body(body, 150.0, ^"CollisionShape2D")
	_close(body.status.health, maxf(0.0, hp - 40.0), "new contact damages survivor again")

func _make_wall() -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	var collision := CollisionShape2D.new()
	collision.name = "Body"
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(20, 100)
	collision.shape = rectangle
	body.add_child(collision)
	_host.add_child(body)
	return body

func _expected_body_rect(type: StringName) -> Rect2:
	var expected: Dictionary = EXPECTED_GEOMETRY[String(type)]
	return Rect2(-expected.size * expected.hotspot, expected.size)

func _body_geometry_contract() -> void:
	var body := _car.get_node(^"Body") as CollisionShape2D
	var expected := _expected_body_rect(_resource.key)
	var actual: Rect2 = body.transform * body.shape.get_rect()
	_close(actual.position.x, expected.position.x, "body horizontal origin follows scaled hotspot")
	_close(actual.position.y, expected.position.y, "body vertical origin follows scaled hotspot")
	_close(actual.size.x, expected.size.x, "body width uses default instance")
	_close(actual.size.y, expected.size.y, "body height uses default instance")
	for angle in [0.0, PI * 0.5, PI, -PI * 0.5]:
		_car.global_rotation = angle
		var side := Vector2.from_angle(angle + PI * 0.5)
		var exit := _car.exit_position(_player)
		var expected_exit := _car.global_position + expected.get_center().rotated(angle) \
			+ side * (expected.size.y * 0.5 + 8.0)
		_close(exit.distance_to(expected_exit), 0.0, "exit follows actual body centre and side edge")
		var state := _car.to_dict()
		_check(Vector2(state.position[0], state.position[1]) == _car.global_position, "saved vehicle origin remains stable")

func _body_geometry_gap() -> void:
	var gap := 70.0 if _resource.key == &"uaz" else 84.0
	for direction in [-1.0, 1.0]:
		var wall := _make_wall()
		(wall.get_node(^"Body").shape as RectangleShape2D).size = Vector2(4, 200)
		wall.global_position = _car.global_position + Vector2(direction * (gap * 0.5 + 2.0), 0)
	await _frames(2)
	var body := _car.get_node(^"Body") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body.shape
	query.transform = body.global_transform
	query.collision_mask = PhysicsLayers.WORLD
	query.exclude = [_car.get_rid()]
	_check(_car.get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty(), "scaled vehicle body fits independently sized gap")
	var before := _car.global_position
	_car.velocity = Vector2.DOWN * 100.0
	_car.move_and_slide()
	_check(_car.get_slide_collision_count() == 0 and _car.global_position.y > before.y, "actual body passes gap without collision")

func _tank_damage_path(moving_car: bool, empty_fuel: bool) -> void:
	if moving_car:
		_check(_car.enter(_player), "enter before tank collision")
	if empty_fuel:
		_car._set_fuel(0.0)
	var tank := _make_creature("zed_tank")
	var tank_health := tank.status.health
	if moving_car:
		await _hit_body(tank, 10.0, ^"CollisionShape2D")
	else:
		var shape := tank.get_node(^"CollisionShape2D") as CollisionShape2D
		var rect: Rect2 = shape.transform * shape.shape.get_rect()
		tank.global_position = _car.global_position + Vector2(-_resource.body_size.x * 0.5 - rect.end.x - 0.1, -rect.get_center().y)
		await _frames(2)
		await get_tree().physics_frame
		tank.move_along(Vector2.RIGHT, 100.0, 1.0 / 60.0)
		_check(tank.get_slide_collision_count() > 0, "moving tank actually contacts parked car")
	_close(_car.health, _expected.health - 25.0, "tank contact damages car without speed or fuel condition")
	_close(tank.status.health, tank_health, "tank receives no vehicle ram damage")
	_check_collision_sound("hard", true)
	for index in 3:
		await get_tree().physics_frame
		tank.move_along(Vector2.LEFT if moving_car else Vector2.RIGHT, 100.0, 1.0 / 60.0)
		_car._physics_process(0.0)
	_close(_car.health, _expected.health - 25.0, "both contact directions share one charge until separation")
	tank.global_position.y += 200.0
	await _frames(2)
	await get_tree().physics_frame
	tank.move_along(Vector2.RIGHT, 100.0, 1.0 / 60.0)
	_car._physics_process(0.0)
	await _hit_body(tank, 10.0, ^"CollisionShape2D")
	_close(_car.health, _expected.health - 50.0, "new tank contact charges again after separation")

func _melee_damage_path(kind: String) -> void:
	var actor: Node2D = _player
	var weapon: DurabilityItem
	if kind == "creature_swing":
		actor = _make_creature("zed_tank")
	elif kind == "fire_axe":
		weapon = ItemCreator.create_from_resource(load("res://item/res/melee_weapon/fire_axe.tres")) as DurabilityItem
		_check(_player.inventory.put_to_inventory(weapon), "equip Fire axe through inventory")
	actor.global_position = _car.global_position - Vector2(_resource.body_size.x * 0.5 + 4.0, 0.0)
	var attacker: MeleeAttacker = load("res://combat/melee_attacker.tscn").instantiate()
	actor.add_child(attacker)
	attacker.set_physics_process(false)
	attacker.rng.seed = 104729
	var independent := RandomNumberGenerator.new()
	independent.seed = 104729
	var base := 60.0 if weapon != null else 10.0 + independent.randi_range(-5, 5)
	var critical := roundi(independent.randf() * 100.0) <= (25.0 if weapon != null else 10.0)
	if critical:
		base *= 2.0
	var expected_damage := roundf(base + independent.randf_range(-base / 4.0, base / 4.0))
	var hits := []
	var obstacles := [0]
	attacker.target_hit.connect(func(target, info): hits.append({"target": target, "amount": info.amount}))
	attacker.obstacle_hit.connect(func(_at): obstacles[0] += 1)
	await _frames(2)
	_check(attacker.swing(Vector2.RIGHT), "actual melee swing starts")
	attacker.step(0.0)
	_check(hits.size() == 1 and hits[0].target == _car and obstacles[0] == 0, "world vehicle receives the actual swing")
	_close(_car.health, _expected.health - expected_damage, "melee payload reaches shared health once")
	_check(not attacker.is_swinging(), "vehicle hit consumes swing")
	if weapon != null:
		_close(weapon.durability, 99.8, "vehicle target uses Fire axe hit wear")
		actor.global_position = Vector2.ZERO
		var wall := _make_wall()
		wall.global_position = Vector2(14, 0)
		await _frames(2)
		attacker.step(2.0)
		_check(attacker.swing(Vector2.RIGHT), "next weapon swing starts against ordinary world obstacle")
		attacker.step(0.0)
		_check(obstacles[0] == 1 and hits.size() == 1, "ordinary hard world obstacle retains feedback")
		_close(weapon.durability, 98.8, "ordinary obstacle retains fixed wear")

func _shrapnel_damage_path(lethal: bool) -> void:
	if lethal:
		_car.take_damage(DamageInfo.new(_car.health - 75.0, DamageInfo.Source.COLLISION))
		_check(_car.enter(_player), "driver enters before lethal shrapnel")
	else:
		_player.global_position = Vector2.ZERO
	var deaths := [0]
	_player.died.connect(func(): deaths[0] += 1)
	await _frames(2)
	var burst := ShrapnelBurst.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 104729
	_check(burst.configure(rng, PackedInt32Array([1]), 0.0, 0.0), "configure real single shrapnel ray")
	burst.position = _car.global_position - Vector2(_resource.body_size.x * 0.5 + 5.0, 0.0)
	var traces := []
	burst.batch_fired.connect(func(batch): traces.append_array(batch))
	_host.add_child(burst)
	burst.set_physics_process(false)
	_check(traces.size() == 1 and traces[0].hit, "actual shrapnel ray resolves car body")
	_close(_car.health, 0.0 if lethal else _expected.health - 75.0, "shrapnel fixed payload damages vehicle")
	_check(deaths[0] == int(lethal), "shrapnel causes exactly the expected driver deaths")
	if lethal:
		_check(_car.is_queued_for_deletion() and _player.status.health == 0.0 and not _player.is_driving(), "lethal shrapnel destroys car and detaches driver")
		_check(_player.state_machine.current == _player.state_machine.get_state(PlayerState.DEAD), "shrapnel driver death follows normal state flow")

func _projectile_damage_path(weapon_name: String, ammo_name: String) -> void:
	var firer: RangedFirer
	var weapon: RangedWeapon
	var shooter := weapon_name.begins_with("shooter_")
	var pellets := 5 if weapon_name in ["remington_870", "shooter_pellets"] else 1
	var expected_damage := 18.0 if weapon_name == "shooter_pellets" else 25.0
	if shooter:
		var actor := _make_creature("zed_shooter")
		actor.global_position = _car.global_position - Vector2(_resource.body_size.x * 0.5 + 10.0, 0)
		firer = actor.firer
	else:
		_player.global_position = _car.global_position - Vector2(_resource.body_size.x * 0.5 + 10.0, 0)
		weapon = ItemCreator.create_from_resource(load("res://item/res/ranged_weapon/%s.tres" % weapon_name)) as RangedWeapon
		_check(_player.inventory.put_to_inventory(weapon), "equip named projectile weapon")
		_check(_player.weapon_hands.set_held(PlayerInventory.EquipmentType.PISTOL if weapon_name == "pm" else PlayerInventory.EquipmentType.MAIN_WEAPON), "hold actual ranged slot")
		var ammo_resource := load("res://item/res/number_item/%s.tres" % ammo_name) if not ammo_name.is_empty() else weapon.get_resource().ammo_types[0]
		var ammo := ItemCreator.create_from_resource(ammo_resource) as NumberItem
		ammo.number = 1
		_check(weapon.reload(ammo) == 1, "load one named projectile")
		firer = _player.ranged_firer
		expected_damage = (50.0 if ammo_name == "crafted_arrow" else 75.0) if not ammo_name.is_empty() else (23.0 if weapon_name == "pm" else 20.0)
	firer.set_physics_process(false)
	firer.muzzle.position = Vector2.ZERO
	firer.emits_noise = false
	firer.dispersion = 0.0
	firer.rng.seed = 104729
	var hits := []
	firer.target_hit.connect(func(target, info): hits.append({"target": target, "amount": info.amount, "source": info.source}))
	var arrows: Array[ArrowProjectile] = []
	firer.arrow_launched.connect(func(arrow): arrow.set_physics_process(false); arrows.append(arrow))
	await _frames(2)
	if shooter:
		_check(firer.fire_fixed(Vector2.RIGHT, expected_damage, 0.0, pellets) == pellets, "every actual shooter projectile hits")
	else:
		_check(firer.fire(weapon, Vector2.RIGHT), "actual equipped weapon fires")
		_check(weapon.get_round_count() == 0, "actual projectile consumes loaded round")
	if not ammo_name.is_empty():
		_check(arrows.size() == 1, "actual bow launches one arrow")
		if not arrows.is_empty():
			arrows[0].step(1.0)
			_check(arrows[0].is_queued_for_deletion(), "arrow ends on vehicle surface")
	else:
		_check(hits.size() == pellets, "every ray delivers one actual payload")
		for hit in hits:
			_check(hit.target == _car and hit.source == DamageInfo.Source.BULLET, "ray uses shared vehicle bullet receiver")
			_close(hit.amount, expected_damage, "vehicle receives fixed projectile payload")
	_close(_car.health, _expected.health - expected_damage * pellets, "all real projectile kinds damage shared health")

func _make_creature(key: String) -> CreatureBody:
	var type := load("res://creature/resources/%s.tres" % key) as CreatureResource
	var body := type.scene.instantiate() as CreatureBody
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	body.setup(type, rng)
	_host.add_child(body)
	body.set_physics_process(false)
	body.status.set_physics_process(false)
	if key == "zed_buried":
		body.state_machine.set_state(&"Emerge")
		(body.state_machine.current as CreatureEmergeState)._on_animation_finished()
	else:
		body.state_machine.set_state(&"Idle")
	return body

func _bind_test_world(root: Node2D) -> void:
	var service := LootService.new()
	root.add_child(service)
	service.bind_world(root, root, [], 104729)

func _hit_body(body: PhysicsBody2D, speed: float, shape_path: NodePath, seconds := 0.0) -> void:
	var shape := body.get_node(shape_path) as CollisionShape2D
	var rect: Rect2 = shape.transform * shape.shape.get_rect()
	var edge := -rect.position.x if speed > 0.0 else -rect.end.x
	var car_rect := _expected_body_rect(_resource.key)
	body.global_position = _car.global_position + Vector2(
		(car_rect.end.x + 0.1 if speed > 0.0 else car_rect.position.x - 0.1) + edge,
		car_rect.get_center().y - rect.get_center().y)
	_car.motion.reset(0.0)
	if _car.driver != null:
		_car.motion.advance(0.001, signf(speed), 0.0, true)
	_car.motion.speed = speed
	_car.motion.travel_direction = 0.0 if speed > 0.0 else PI
	await _frames(2)
	await get_tree().physics_frame
	_car._physics_process(seconds)
	_check(_car.get_slide_collision_count() > 0, "actual slide collision occurred")

func _driver_inventory() -> void:
	var drink := ItemCreator.create_from_resource(load("res://item/res/status_item/spite.tres")) as NumberItem
	drink.number = 1
	_check(_player.inventory.store_item(drink), "store drink before entry")
	var inventory_ui := load("res://gui/inventory_ui.tscn").instantiate() as InventoryUI
	_host.add_child(inventory_ui)
	inventory_ui.setup(_player)
	inventory_ui.close_inventory()
	inventory_ui.opened_changed.connect(func(open):
		_player.locks.set_locked(inventory_ui, ControlLocks.COMBAT, open))
	_check(_car.enter(_player), "enter before inventory")
	_check(_player.inventory.item_actions.can_act(), "real item service remains available in cabin")
	inventory_ui.open_inventory()
	_check(inventory_ui.is_open, "inventory opens while driving")
	_check(not _car.accepts_driving_input(), "inventory signal blocks driving input")
	var options := inventory_ui.item_actions.create_options(drink)
	var consume: ItemActions.ItemAction
	for option in options:
		if option.name == &"Consume":
			consume = option
	_check(consume != null, "consume action available from real cabin inventory")
	if consume != null:
		consume.action.call()
		_check(_player.status.action_runner.active, "consumption starts while driving")
		_check(not _car.accepts_driving_input(), "item use blocks driving")
		_player.status.thirst = 50.0
		_player.status.tick(2.0)
		_check(not _player.inventory.contains_instance(drink), "consumption commits cabin inventory cost")
		_check(_player.status.thirst > 79.0, "consumption applies drink benefit in cabin")
	var ground_drink := ItemCreator.create_from_resource(load("res://item/res/status_item/spite.tres")) as NumberItem
	ground_drink.number = 1
	_check(not _player.inventory.can_query_item(ground_drink), "unowned ground item cannot be queried inside vehicle")
	inventory_ui.close_inventory()
	_check(_car.accepts_driving_input(), "closing inventory resumes car controls")
	_car.exit()
	_check(_player.inventory.can_query_item(ground_drink), "ground query restored outside vehicle")

func _maintenance_setup(refuelling: bool, capped := false) -> NumberItem:
	var type: ItemResource = load("res://item/res/number_item/gasoline.tres" if refuelling \
		else "res://item/res/number_item/car_toolbox.tres")
	var item := ItemCreator.create_from_resource(type) as NumberItem
	_check(_player.inventory.store_item(item), "store named maintenance item")
	if refuelling:
		_car._set_fuel(_expected.fuel - (10.0 if capped else 75.0))
	else:
		_car.take_damage(DamageInfo.new(10.0 if capped else _expected.health * 0.8, DamageInfo.Source.COLLISION))
	return item

func _maintenance_value(refuelling: bool) -> float:
	return _car.fuel if refuelling else _car.health

func _maintenance_provider() -> VehicleMaintenanceProvider:
	return _player.inventory.item_actions._find_provider(&"vehicle_maintenance") as VehicleMaintenanceProvider

func _maintenance_completion(refuelling: bool, capped: bool) -> void:
	var item := _maintenance_setup(refuelling, capped)
	var before := _maintenance_value(refuelling)
	var duration := 6.0 if refuelling else 5.0
	var maximum: float = _expected.fuel if refuelling else _expected.health
	var gain: float = 50.0 if refuelling else _expected.health / 4.0
	var observations := {"count": 0, "cost_seen": false, "reentry_rejected": false}
	var changed: Signal = _car.fuel_changed if refuelling else _car.health_changed
	changed.connect(func(_value):
		observations.count += 1
		observations.cost_seen = item.number == 0
		observations.reentry_rejected = not _player.inventory.can_manage_items())
	_maintenance_provider().execute(item, _player.inventory.item_actions, [])
	_check(_player.status.action_runner.active, "maintenance starts")
	_close(_player.status.item_use_remaining, duration, "maintenance action duration")
	_player.status.tick(duration - 0.25)
	_check(item.number == 1 and _maintenance_value(refuelling) == before, "waiting has no item or vehicle cost")
	_player.status.tick(0.25)
	_check(not _player.status.action_runner.active and item.number == 0, "completion consumes exactly selected item")
	_close(_maintenance_value(refuelling), minf(maximum, before + gain), "maintenance gain and capacity")
	_check(observations.count == 1 and observations.cost_seen and observations.reentry_rejected, "vehicle signal sees committed cost and rejects reentry")
	if not refuelling:
		_check(not _car.wrecked, "quarter health repair clears damage threshold")
	_player.status.tick(duration)
	_check(observations.count == 1, "completion does not repeat")

func _maintenance_invalid(refuelling: bool, invalid: String) -> void:
	var item := _maintenance_setup(refuelling)
	var before := _maintenance_value(refuelling)
	var duration := 6.0 if refuelling else 5.0
	_maintenance_provider().execute(item, _player.inventory.item_actions, [])
	_check(_player.status.action_runner.active, "start before invalidation")
	_player.status.tick(1.0)
	match invalid:
		"cancel": _player.status.cancel_action()
		"actor_moved": _player.position += Vector2(100, 0)
		"target_moved": _car.position += Vector2(100, 0)
		"target_queued": _car.queue_free()
		"target_removed": _host.remove_child(_car)
		"target_reparented":
			var parent := Node2D.new()
			_host.add_child(parent)
			_car.reparent(parent)
		"item_changed": item.resource = load("res://item/res/number_item/matches.tres")
		"inventory_replaced":
			_player.locks.remove_lock(_player.status)
			_check(_player.inventory.replace_data(InventoryData.new()), "replace source generation")
		"provider_removed": _player.inventory.item_actions.unregister_provider(&"vehicle_maintenance")
		"external_lock": _player.locks.set_locked(self, ControlLocks.ITEMS, true)
		"driver_attached": _check(_player.attach_vehicle(_car), "attach while saved callback is pending")
		"full_at_completion":
			if refuelling: _car.refuel(_expected.fuel)
			else: _car.repair(_expected.health)
	_player.status.tick(duration)
	_check(item.number == 1, "cancelled or stale callback preserves item")
	if is_instance_valid(_car) and not _car.is_queued_for_deletion():
		if invalid != "full_at_completion": _close(_maintenance_value(refuelling), before, "stale callback preserves vehicle value")
		if invalid == "target_removed": _car.free()
	if _player.is_driving(): _player.detach_vehicle(_car)

func _maintenance_rejections(refuelling: bool) -> void:
	var item := _maintenance_setup(refuelling)
	var service := _player.inventory.item_actions
	var provider := _maintenance_provider()
	var options := provider.collect(item, service)
	_check(options.size() == 1, "maintenance choice appears outside")
	var old: ItemActions.ItemAction
	for option in service.create_options(item):
		if option.name == (&"Refuel" if refuelling else &"Repair"): old = option
	_check(old != null, "capture real menu callback")
	_check(_car.enter(_player), "enter before stale menu")
	_check(provider.collect(item, service).is_empty() and not provider.can_execute(item, service, []), "driver has no maintenance choice")
	provider.execute(item, service, [])
	if old != null: old.action.call()
	_check(not _player.status.action_runner.active and item.number == 1, "direct and old menu cannot act inside car")
	_check(service.resolve_action({"kind": "vehicle_refuel" if refuelling else "vehicle_repair"}).is_empty(), "driver action recovery rejected")
	_car.exit()
	_player.position = _car.position + Vector2(100, 0)
	provider.execute(item, service, [])
	_check(not _player.status.action_runner.active and item.number == 1, "distant vehicle rejected")
	_player.position = _car.position
	if refuelling: _car.refuel(_expected.fuel)
	else: _car.repair(_expected.health)
	provider.execute(item, service, [])
	_check(not _player.status.action_runner.active and item.number == 1, "full capacity rejects without cost")

func _maintenance_restore(refuelling: bool) -> void:
	var item := _maintenance_setup(refuelling)
	var duration := 6.0 if refuelling else 5.0
	var before := _maintenance_value(refuelling)
	var gain: float = 50.0 if refuelling else _expected.health / 4.0
	var service := _player.inventory.item_actions
	_maintenance_provider().execute(item, service, [])
	_player.status.tick(1.0)
	var saved := _player.status.to_dict()
	_player.status.cancel_action()
	for key in ["duration", "remaining", "type", "spawn_id", "project_item_id", "target"]:
		var invalid := saved.duplicate(true)
		invalid.action[key] = -1.0 if key in ["duration", "remaining", "project_item_id"] else "missing"
		_check(not _player.status.from_dict(invalid, service.resolve_action), "invalid saved identity or duration rejected: " + key)
		_check(not _player.status.action_runner.active, "failed restore remains idle")
	_check(_player.status.from_dict(saved, service.resolve_action), "restore valid maintenance action")
	_close(_player.status.item_use_remaining, duration - 1.0, "resume remaining duration")
	_player.status.tick(duration - 1.25)
	_check(item.number == 1 and _maintenance_value(refuelling) == before, "restored waiting has zero cost")
	_player.status.tick(0.25)
	_check(item.number == 0, "restored completion consumes exact instance")
	_close(_maintenance_value(refuelling), before + gain, "restored completion applies maintenance amount")

func _driver_world_actions() -> void:
	var service := _player.inventory.item_actions
	_check(EXPECTED_WORLD_SOURCES.size() == 4, "two water containers and two fishing rods covered")
	var pump := load("res://environment/objects/waterpump.tscn").instantiate() as WaterPump
	pump.position = _car.position
	_host.add_child(pump)
	var nest := load("res://environment/objects/fishing/fish_nest.tscn").instantiate() as FishNest
	nest.position = _car.position
	_host.add_child(nest)
	nest.set_physics_process(false)
	await _frames(3)
	for project_id in EXPECTED_WORLD_SOURCES:
		_check(_player.inventory.replace_data(InventoryData.new()), "reset inventory for single source")
		var item := ItemCreator.create_item_from_id(project_id)
		_check(item.resource.id == project_id and item.resource.item_name == EXPECTED_WORLD_SOURCES[project_id].name,
			"world action source project item id and name match")
		_check(_player.inventory.store_item(item), "store " + String(item.resource.item_name))
		var provider_id: StringName = EXPECTED_WORLD_SOURCES[project_id].provider
		var provider := service._find_provider(provider_id)
		_check(provider.can_execute(item, service, []), "outside choice accepts " + String(item.resource.item_name))
		var old: ItemActions.ItemAction
		for option in service.create_options(item):
			if option.name in [&"Fill", &"Fish"]: old = option
		_check(old != null, "capture actual outside menu")
		_check(_car.enter(_player), "enter with world action source")
		_check(provider.collect(item, service).is_empty(), "driver menu blocks " + String(provider_id))
		provider.execute(item, service, [])
		if old != null: old.action.call()
		_check(not _player.status.action_runner.active, "direct world provider does not begin")
		if item is NumberItem:
			_check(not pump.fill(_player, item) and not pump.drink(_player), "direct water target rejects driver")
		else:
			_check(not nest.fish(_player, item, RandomNumberGenerator.new()), "direct fish target rejects driver")
		_car.exit()
		_player.position = _car.position
		await _frames(3)
	var catalog := (_player.deploy_controller as DeployController).catalog
	_check(catalog.entries.size() == 7 and EXPECTED_DEPLOYMENT_SOURCES.size() == 7, "all seven deployment recipes covered")
	for key in EXPECTED_DEPLOYMENT_SOURCES:
		var entry := catalog.for_key(key)
		_check(entry != null, "deployment recipe exists: " + String(key))
		if entry == null: continue
		_check(_player.inventory.replace_data(InventoryData.new()), "reset for deployment source")
		_check(entry.requires_equipped == (key == &"tent"), "deployment equipment requirement matches " + String(key))
		if key != &"tent":
			var backpack := ItemCreator.create_from_resource(load("res://item/res/gear/mountain_backpack.tres"))
			_check(_player.inventory.put_to_inventory(backpack), "equip source capacity")
		var sources: Array[Item] = []
		var expected_components: Dictionary = EXPECTED_DEPLOYMENT_SOURCES[key]
		_check(entry.components.size() == expected_components.size(), "deployment source count matches " + String(key))
		var actual_components := {}
		for component in entry.components:
			actual_components[component.item.resource_path] = component.quantity
		_check(actual_components == expected_components, "deployment materials and quantities match " + String(key))
		for source_path in expected_components:
			var source := ItemCreator.create_from_resource(load(source_path))
			if source is NumberItem: source.number = expected_components[source_path]
			_check(_player.inventory.put_to_inventory(source), "store deployment " + String(source.resource.item_name))
			sources.append(source)
		_check(_player.deploy_controller.can_start(entry, sources), "outside deployment is eligible: " + String(entry.key))
		_check(_car.enter(_player), "enter with valid deployment sources")
		_check(not _player.deploy_controller.can_start(entry, sources) \
			and not _player.deploy_controller.start(entry, sources), "direct deployment rejects " + String(entry.key))
		_car.exit()
		_player.position = _car.position
	_check(_player.deploy_controller.state == DeployController.State.IDLE, "deployment remains idle inside car")

func _driver_raw_food() -> void:
	var service := _player.inventory.item_actions
	var provider := service._find_provider(&"raw_food") as RawFoodProvider
	var fire := load("res://deploy/campfire.tscn").instantiate() as Campfire
	fire.position = _car.position
	_host.add_child(fire)
	fire.set_physics_process(false)
	_check(fire.ignite(), "light cooking fixture")
	provider.fireplace_query = func(_actor): return fire
	_check(provider.COOKED_ITEMS.size() == 6 and EXPECTED_RAW_FOOD.size() == 6, "all six raw foods covered")
	for project_id in EXPECTED_RAW_FOOD:
		var item := ItemCreator.create_item_from_id(project_id) as NumberItem
		_check(item.resource.id == project_id and item.resource.item_name == EXPECTED_RAW_FOOD[project_id],
			"raw food project item id and name match")
		_check(_player.inventory.store_item(item), "store " + String(item.resource.item_name))
		_check(provider.can_execute(item, service, [&"cook"]), "cook available outside")
		_check(_car.enter(_player), "enter with raw food")
		var choices := provider.collect(item, service)
		_check(choices.size() == 1 and choices[0].name == &"Eat raw", "only raw consumption remains inside")
		provider.execute(item, service, [&"cook"])
		_check(not _player.status.action_runner.active and item.number == 1, "direct cooking forbidden inside")
		provider.execute(item, service, [&"eat_raw"])
		_check(_player.status.action_runner.active, "raw consumption starts inside")
		_player.status.hunger = 30.0
		_player.status.tick(3.0)
		_check(item.number == 0 and _player.status.hunger > 30.0, "raw consumption commits in cabin")
		_car.exit()
		_player.position = _car.position
	var pending := ItemCreator.create_item_from_id(RawFoodProvider.PROJECT_RAW_STEAK) as NumberItem
	_check(_player.inventory.store_item(pending), "store pending raw steak")
	provider.execute(pending, service, [&"cook"])
	_check(_player.status.action_runner.active, "begin cooking before forced attachment")
	_check(_player.attach_vehicle(_car), "attachment while cooking callback remains")
	_player.status.tick(5.0)
	_check(pending.number == 1, "pending cooking aborts without cost inside cabin")
	_player.detach_vehicle(_car)

func _driver_saved_world_action(kind: String) -> void:
	var service := _player.inventory.item_actions
	var pump := load("res://environment/objects/waterpump.tscn").instantiate() as WaterPump
	pump.position = _car.position
	_host.add_child(pump)
	var nest := load("res://environment/objects/fishing/fish_nest.tscn").instantiate() as FishNest
	nest.position = _car.position
	_host.add_child(nest)
	nest.set_physics_process(false)
	var item: Item
	var fire := load("res://deploy/campfire.tscn").instantiate() as Campfire
	fire.position = _car.position
	_host.add_child(fire)
	fire.set_physics_process(false)
	_check(fire.ignite(), "light saved cooking fixture")
	var food_provider := service._find_provider(&"raw_food") as RawFoodProvider
	food_provider.fireplace_query = func(_actor): return fire
	if kind != "pump_drink":
		var project_id := 70 if kind == "raw_food" else (82 if kind == "water_fill" else 93)
		var source_name: StringName = &"Raw Steak" if kind == "raw_food" else EXPECTED_WORLD_SOURCES[project_id].name
		item = ItemCreator.create_item_from_id(project_id)
		_check(item.resource.id == project_id and item.resource.item_name == source_name, "saved action project item id and name match")
		_check(_player.inventory.store_item(item), "store " + String(item.resource.item_name))
		if kind == "water_fill": item.water_remaining = 25.0
	_player.status.thirst = 30.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("saved_world_action")
	(service._find_provider(&"fishing") as FishingProvider).rng = rng
	await _frames(3)
	var started: bool
	if kind == "raw_food":
		food_provider.execute(item, service, [&"cook"])
		started = _player.status.action_runner.active
	else:
		started = pump.drink(_player) if kind == "pump_drink" else \
			(pump.fill(_player, item) if kind == "water_fill" else nest.fish(_player, item, rng))
	_check(started, "begin actual " + kind + " before saving")
	_player.status.tick(0.5)
	var saved := _player.status.to_dict()
	_player.status.cancel_action()
	_check(pump.available() and not nest.in_use(), "original cancellation releases target")
	_check(saved.action.kind == kind and saved.action.has_all(["duration", "remaining", "target"])
		and (kind == "pump_drink" or saved.action.has("sources")),
		"actual saved world action record is complete")
	_check(_player.status.from_dict(saved, service.resolve_action), "complete saved action restores outside before driving")
	_check(_player.status.action_runner.active, "outside restoration begins a real action")
	_close(_player.status.item_use_remaining, float(saved.action.remaining), "outside restoration preserves remaining duration")
	_player.status.cancel_action()
	_check(pump.available() and not nest.in_use(), "outside restored cancellation releases target")
	var inventory_before := _player.inventory.data.to_dict()
	var pump_before := pump.to_dict()
	var nest_before := nest.to_dict()
	var random_before := rng.state
	var fire_before := fire.to_dict()
	var target: Node = fire if kind == "raw_food" else (nest if kind == "fishing" else pump)
	_check(_car.enter(_player), "enter with real saved world action")
	_check(service.resolve_action(saved.action, func(_path): return target).is_empty(), "driver service rejects complete saved record")
	_check(not _player.status.from_dict(saved, service.resolve_action), "driver status rejects saved world action")
	_check(not _player.status.action_runner.active and pump.available() and not nest.in_use(), "failed restore leaves no action or target reservation")
	for cancel in ([true, false] if kind != "raw_food" else []):
		var callbacks := nest.restore_action(_player, item, rng) if kind == "fishing" else pump.restore_action(_player, item)
		_check(not callbacks.is_empty(), "direct target prepares callbacks without starting")
		if not callbacks.is_empty():
			callbacks.cancel.call() if cancel else callbacks.complete.call()
		_check(pump.available() and not nest.in_use(), "unused or invalid callback releases target")
	_check(_player.inventory.data.to_dict() == inventory_before and pump.to_dict() == pump_before \
		and nest.to_dict() == nest_before and fire.to_dict() == fire_before and rng.state == random_before,
		"driver callback has no water, tool, nest, fire, item or random cost")
	_car.exit()
	_player.position = _car.position
	_check(_player.status.from_dict(saved, service.resolve_action), "same saved action remains restorable after exit")
	_close(_player.status.item_use_remaining, float(saved.action.remaining), "restored action preserves actual remaining duration")
	_player.status.cancel_action()
	_check(pump.available() and not nest.in_use(), "restored cancellation releases target")

func _driver_planting_and_lighting() -> void:
	var service := _player.inventory.item_actions
	var controller := _player.plant_controller as PlantController
	controller.entities_root = _host
	controller.soil_query = func(_position): return &""
	var bag := ItemCreator.create_from_resource(load("res://item/res/gear/mountain_backpack.tres"))
	_check(_player.inventory.put_to_inventory(bag), "equip planting storage")
	var tool := ItemCreator.create_from_resource(PlantController.TOOLS[0])
	_check(_player.inventory.put_to_inventory(tool), "equip gardening tool")
	_player.weapon_hands.set_held(PlayerInventory.EquipmentType.MELEE_WEAPON)
	var provider := service._find_provider(&"planting")
	_check(controller.CROPS.size() == 6 and EXPECTED_PLANTING_SOURCES.size() == 6, "all six planting sources covered")
	for source_path in EXPECTED_PLANTING_SOURCES:
		var source := load(source_path) as ItemResource
		_check(source.item_name == EXPECTED_PLANTING_SOURCES[source_path], "planting source name matches independent resource path")
		var item := ItemCreator.create_from_resource(source)
		_check(_player.inventory.store_item(item), "store " + String(source.item_name))
		_check(provider.can_execute(item, service, []) and controller.placement_reason() == &"", "valid outside planting " + String(source.item_name))
		var old: ItemActions.ItemAction
		for option in service.create_options(item):
			if option.name == &"Plant": old = option
		_check(old != null, "capture actual planting menu")
		var before := item.to_dict()
		_check(_car.enter(_player), "enter with valid planting source")
		_check(provider.collect(item, service).is_empty(), "driver has no plant menu")
		provider.execute(item, service, [])
		if old != null: old.action.call()
		_check(not controller.start(item) and not controller.active and not _player.status.action_runner.active, "all planting entry points reject driver")
		_check(item.to_dict() == before, "rejected planting preserves source")
		_car.exit()
		_player.position = _car.position
	var fire := load("res://deploy/campfire.tscn").instantiate() as Campfire
	fire.position = _car.position
	_host.add_child(fire)
	fire.set_physics_process(false)
	var matches := ItemCreator.create_from_resource(CampfireProvider.MATCHES)
	_check(_player.inventory.store_item(matches), "store Matches")
	var lighting := service._find_provider(&"campfire_lighting")
	await _frames(3)
	_check(lighting.can_execute(matches, service, [fire]), "outside lighting is eligible")
	_check(_car.enter(_player), "enter before direct lighting")
	_check(lighting.collect(matches, service).is_empty(), "driver has no light menu")
	lighting.execute(matches, service, [fire])
	_check(not _player.status.action_runner.active and fire.burn_remaining == 0.0, "direct lighting rejects driver")
	_car.exit()
	_player.position = _car.position
	lighting.execute(matches, service, [fire])
	_check(_player.status.action_runner.active, "outside lighting starts actual action")
	_check(_player.attach_vehicle(_car), "attach while lighting callback waits")
	_player.status.tick(CampfireProvider.LIGHT_SECONDS)
	_check(matches.number == 1 and fire.burn_remaining == 0.0 and not _player.status.action_runner.active, "pending lighting aborts inside without cost")
	_player.detach_vehicle(_car)

func _maintenance_two_players(refuelling: bool) -> void:
	var item := _maintenance_setup(refuelling, true)
	var second := load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(second)
	second.set_physics_process(false)
	second.status.set_physics_process(false)
	second.position = _car.position
	var second_item := ItemCreator.create_from_resource(item.resource) as NumberItem
	_check(second.inventory.store_item(second_item), "second player stores " + String(item.resource.item_name))
	var second_provider := second.inventory.item_actions._find_provider(&"vehicle_maintenance")
	_maintenance_provider().execute(item, _player.inventory.item_actions, [])
	second_provider.execute(second_item, second.inventory.item_actions, [])
	_check(_player.status.action_runner.active and second.status.action_runner.active, "both players may wait on same vehicle")
	var duration := 6.0 if refuelling else 5.0
	_player.status.tick(duration)
	second.status.tick(duration)
	_check(item.number == 0 and second_item.number == 1, "only first completion pays when it fills capacity")
	var maximum: float = _expected.fuel if refuelling else _expected.health
	_close(_maintenance_value(refuelling), maximum, "two completions never exceed capacity")
	_bind_test_world(_host)
	var foreign := Node2D.new()
	_host.add_child(foreign)
	_bind_test_world(foreign)
	_car.reparent(foreign)
	if refuelling: _car._set_fuel(maximum - 10.0)
	else: _car.take_damage(DamageInfo.new(10.0, DamageInfo.Source.COLLISION))
	_check(VehicleMaintenanceProvider.find_for(second) == null, "foreign vehicle is not a maintenance target")
	second_provider.execute(second_item, second.inventory.item_actions, [])
	_check(not second.status.action_runner.active and second_item.number == 1, "foreign target cannot begin or consume")

func _indoor_fade() -> void:
	_host.add_to_group(&"game_world")
	var region := PlayerRegion.new()
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(200, 200)
	shape.shape = rectangle
	region.add_child(shape)
	region.position = _car.position
	_host.add_child(region)
	await _frames(3)
	_check(region.has_players(), "foot sensor detects player before entry")
	_check(_car.enter(_player), "enter inside region fixture")
	await _frames(3)
	_check(not region.has_players(), "driver does not count as indoor player")
	var heat := _car.get_node(^"CabinHeat") as HeatSource
	_check((_player.get_node(^"HeatProbe") as HeatProbe).heating_sources().has(heat), "sensor still monitors heating")
	_car.exit()
	await _frames(3)
	_check(region.has_players(), "exit restores room presence detection")

func _add(key: String, suffix: String, callback: Callable) -> void:
	_cases.append({"name": key + "_" + suffix, "type": key, "callback": callback})

func _add_scene(key: String, suffix: String, callback: Callable) -> void:
	_cases.append({"name": key + "_" + suffix, "type": key, "callback": callback, "scene": true})

func _create_scene() -> void:
	_host = Node2D.new()
	get_tree().root.add_child(_host)
	_player = load("res://character/player/player.tscn").instantiate()
	_host.add_child(_player)
	_player.set_physics_process(false)
	_player.status.set_physics_process(false)
	_car = load("res://vehicle/drivable_vehicle.tscn").instantiate()
	_car.configure(_resource, {"health": _resource.max_health, "fuel": _resource.max_fuel})
	_car.position = Vector2(500, 500)
	_host.add_child(_car)
	_car.set_physics_process(false)
	_car.input_player = _player
	_player.global_position = _car.global_position

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame
		await get_tree().process_frame

func _driver_state() -> void:
	var parent := _player.get_parent()
	var camera := _player.get_node(^"Camera2D") as Camera2D
	var bounds := [camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom]
	var layers := Vector2i(_player.collision_layer, _player.collision_mask)
	var held := _player.weapon_hands.held_slot
	_check(_car.enter(_player), "entry succeeds")
	_check(_player.vehicle == _car and _player.is_driving(), "player exposes attachment")
	_check(_player.get_parent() == parent and _player.get_node(^"Camera2D") == camera, "parent and camera stable")
	_check(not _player.get_node(^"Sprites").visible, "paper doll hidden")
	_check(_player.collision_layer == 0 and _player.collision_mask == 0, "body collision disabled")
	_check(_player.get_node(^"BulletHitbox").collision_layer == 0, "driver cannot be shot through cabin")
	_check(not _player.locks.allows(ControlLocks.MOVE | ControlLocks.COMBAT | ControlLocks.INTERACT), "driver controls locked")
	_check(_player.locks.allows(ControlLocks.ITEMS), "inventory items remain available")
	_check(_car.exit(), "exit succeeds")
	_check(not _player.is_driving() and _car.driver == null, "attachment released")
	_check(Vector2i(_player.collision_layer, _player.collision_mask) == layers, "body collision restored")
	_check(_player.get_node(^"BulletHitbox").collision_layer == PhysicsLayers.PLAYER, "bullet target restored")
	_check(_player.get_node(^"Sprites").visible and _player.locks.allows(ControlLocks.ALL), "visibility and permissions restored")
	_check(_player.weapon_hands.held_slot == held, "held weapon restored")
	_check([camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom] == bounds, "camera bounds retained")

func _exit_states() -> void:
	_check(_car.enter(_player), "enter with fuel")
	_car.advance(_car.fuel / _resource.fuel_per_second_forward, 1.0, 0.0)
	_close(_car.fuel, 0.0, "fuel exhausted")
	_check(_car.exit(), "exit without fuel")
	_player.global_position = _car.global_position
	_check(_car.enter(_player), "enter without fuel")
	_car.take_damage(DamageInfo.new(_car.health - _resource.max_health * _resource.wreck_fraction + 1.0, DamageInfo.Source.COLLISION))
	_check(_car.wrecked and _car.exit(), "exit when wrecked")
	_player.global_position = _car.global_position
	_check(_car.enter(_player) and _car.exit(), "enter and exit wrecked vehicle")

func _input_locks() -> void:
	_check(_car.enter(_player) and _car.accepts_driving_input(), "car ignores only its own lock")
	var source := Node.new()
	_host.add_child(source)
	for flags in [ControlLocks.MOVE, ControlLocks.COMBAT, ControlLocks.INTERACT, ControlLocks.ALL]:
		_player.locks.set_locked(source, flags, true)
		_check(not _car.accepts_driving_input(), "external permission blocks all driving controls")
		_player.locks.remove_lock(source)
		_check(_car.accepts_driving_input(), "external permission release resumes driving")
	_player.set_input_enabled(false)
	_check(not _car.accepts_driving_input(), "world input disabled")
	_player.set_input_enabled(true)
	var other := load("res://character/player/player.tscn").instantiate() as Player
	_host.add_child(other)
	other.status.set_physics_process(false)
	other.set_physics_process(false)
	_car.input_player = other
	_check(not _car.accepts_driving_input(), "old driver cannot read rebound input")
	_check(not _car.enter(other), "occupied vehicle rejects another player")
	_car.input_player = _player
	_check(_car.accepts_driving_input(), "rebinding back resumes current driver")
	_player.locks.set_locked(source, ControlLocks.COMBAT, true)
	_car.exit()
	_check(not _player.locks.allows(ControlLocks.COMBAT), "exit preserves other locks")
	_player.locks.remove_lock(source)

func _step_controls(vehicle: DrivableVehicle, seconds: float, forward: bool, reverse: bool,
		left := false, right := false) -> void:
	for pair in [[&"move_up", forward], [&"move_down", reverse], [&"move_left", left], [&"move_right", right]]:
		if pair[1]:
			Input.action_press(pair[0])
		else:
			Input.action_release(pair[0])
	vehicle._physics_process(seconds)
	for action in [&"move_up", &"move_down", &"move_left", &"move_right"]:
		Input.action_release(action)

func _independent_accelerators() -> void:
	_check(_car.enter(_player), "enter before independent controls")
	_car.motion.reset(0.0)
	_car.motion.speed = 100.0
	var start := _car.fuel
	_step_controls(_car, 0.1, true, true, true, true)
	_close(_car.motion.speed, 97.5, "both accelerators coast with reverse drag")
	_close(start - _car.fuel, 0.12, "both accelerators consume both fuel rates")
	_close(_car.motion.heading, 0.0, "both steering controls cancel")
	_car.motion.reset(0.0)
	_car.motion.speed = -100.0
	start = _car.fuel
	_step_controls(_car, 0.1, true, true)
	_close(_car.motion.speed, -97.5, "both accelerators coast while reversing")
	_close(start - _car.fuel, 0.12, "reversing dual accelerators consumes both rates")
	_car._set_fuel(0.06)
	_car.motion.reset(0.0)
	_car.motion.speed = 100.0
	_step_controls(_car, 0.1, true, true)
	_close(_car.fuel, 0.0, "dual accelerator fuel boundary clamps at zero")
	_close(_car.motion.speed, 97.5, "dual accelerator empty remainder retains reverse drag")

func _world_menu_controls() -> void:
	var config := get_tree().root.get_node("GameConfig")
	var saved := Vector2i(config.map_seed, config.level)
	config.map_seed = 1
	config.level = 0
	var world := load("res://world.tscn").instantiate() as GameWorld
	get_tree().root.add_child(world)
	for frame in range(20):
		await _frames(1)
		if world.is_world_ready:
			break
	_check(world.is_world_ready, "real world ready for menu controls")
	var vehicle: DrivableVehicle
	for candidate in world.vehicle_spawner.vehicles():
		candidate.set_physics_process(false)
		if candidate.resource.key == _resource.key:
			vehicle = candidate
	var actor := world.player
	actor.set_physics_process(false)
	actor.status.set_physics_process(false)
	actor.global_position = vehicle.global_position
	vehicle.refuel(_expected.fuel)
	_check(vehicle.enter(actor), "real world vehicle entered")
	world.inventory_ui.close_inventory()
	world.perk_panel.close()
	for menus in ["inventory", "perks", "both"]:
		if menus != "perks":
			world.inventory_ui.open_inventory()
		if menus != "inventory":
			world.perk_panel.toggle()
		_check(not vehicle.accepts_driving_input(), "open menus block forward steering and exit input")
		vehicle.motion.reset(0.0)
		vehicle.motion.speed = 100.0
		var start := vehicle.fuel
		_step_controls(vehicle, 0.1, true, false, false, true)
		_close(vehicle.motion.speed, 80.0, "menu accelerator release selects idle drag")
		_close(start - vehicle.fuel, 0.0, "menu forward input does not consume fuel")
		_close(vehicle.motion.heading, 0.0, "menu blocks steering")
		for forward in [false, true]:
			vehicle.motion.reset(0.0)
			vehicle.motion.speed = 100.0
			start = vehicle.fuel
			_step_controls(vehicle, 0.1, forward, true, false, true)
			_close(vehicle.motion.speed, 75.0, "menu reverse input still brakes")
			_close(start - vehicle.fuel, 0.07 if _resource.key == &"uaz" else 0.05, "menu reverse consumes type specific fuel")
			_close(vehicle.motion.heading, 0.0, "menu reverse does not steer")
		vehicle.motion.reset(0.0)
		vehicle.motion.speed = -100.0
		_step_controls(vehicle, 0.1, false, true)
		_close(vehicle.motion.speed, -125.0, "menu permits continued reversing")
		var source := Node.new()
		world.add_child(source)
		for flags in [ControlLocks.MOVE, ControlLocks.COMBAT, ControlLocks.INTERACT, ControlLocks.ALL]:
			actor.locks.set_locked(source, flags, true)
			vehicle.motion.reset(0.0)
			vehicle.motion.speed = 100.0
			start = vehicle.fuel
			_step_controls(vehicle, 0.1, false, true)
			_close(vehicle.motion.speed, 80.0, "non menu lock also blocks braking")
			_close(vehicle.fuel, start, "non menu lock prevents reverse fuel cost")
			actor.locks.remove_lock(source)
		source.queue_free()
		world.inventory_ui.close_inventory()
		world.perk_panel.close()
	var other := load("res://character/player/player.tscn").instantiate() as Player
	world.entities.add_child(other)
	other.set_physics_process(false)
	other.status.set_physics_process(false)
	world.inventory_ui.open_inventory()
	world.bind_player(other)
	vehicle.motion.reset(0.0)
	vehicle.motion.speed = 100.0
	var start := vehicle.fuel
	_step_controls(vehicle, 0.1, true, true)
	_close(vehicle.motion.speed, 80.0, "old driver cannot brake after input rebinding")
	_close(vehicle.fuel, start, "old driver does not consume rebound input")
	_check(actor.locks.allows_except(vehicle, ControlLocks.COMBAT), "rebound menu releases old player's lock")
	world.bind_player(actor)
	world.inventory_ui.open_inventory()
	vehicle.motion.reset(0.0)
	vehicle.motion.speed = 100.0
	_step_controls(vehicle, 0.1, false, true)
	_close(vehicle.motion.speed, 75.0, "rebinding back restores menu braking")
	_check(vehicle.exit(), "explicit exit remains available with menus open")
	_check(not actor.locks.allows(ControlLocks.COMBAT), "exit preserves menu lock")
	world.inventory_ui.close_inventory()
	_check(actor.locks.allows(ControlLocks.ALL), "closing menu releases final lock")
	world.queue_free()
	await _frames(3)
	config.map_seed = saved.x
	config.level = saved.y

func _follow_and_input() -> void:
	_check(_car.enter(_player), "enter before motion")
	_car.set_physics_process(true)
	Input.action_press(&"move_up")
	await _frames(12)
	Input.action_release(&"move_up")
	_car.set_physics_process(false)
	_check(_car.global_position.x > 500.0, "global input drives car")
	_check(_player.global_position.is_equal_approx(_car.global_position), "driver follows within physics frame")
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	_car._unhandled_input(event)
	_check(not _player.is_driving(), "interaction input exits car")

func _actual_fuel() -> void:
	_check(_car.enter(_player), "enter before fuel test")
	var start := _car.fuel
	_car.advance(10.0, 1.0, 0.0)
	_close(start - _car.fuel, _expected.forward_fuel, "actual ten seconds forward")
	start = _car.fuel
	_car.advance(10.0, -1.0, 0.0)
	_close(start - _car.fuel, _expected.reverse_fuel, "actual ten seconds reverse")
	start = _car.fuel
	_car.advance(5.0, 0.0, 1.0)
	_close(_car.fuel, start, "idle does not burn")
	_car.advance(_car.fuel / _resource.fuel_per_second_forward, 1.0, 0.0)
	_check(not _car.engine_ok() and not _car.get_node(^"Engine").playing, "empty tank stops engine")
	_car.motion.reset(0.0)
	_car.refuel(_resource.fuel_per_second_forward * 0.25)
	_car.advance(1.0, 1.0, 0.0)
	_close(_car.fuel, 0.0, "fuel limit clamps consumption")
	_close(_car.motion.speed, 0.0, "only powered time accelerates and remainder coasts to stop")
	_car.refuel(_resource.max_fuel * 2.0)
	_close(_car.fuel, _resource.max_fuel, "refuel cap")
	_check(not _car.refuel(50.0), "full tank rejects refuel")

func _cabin_heat() -> void:
	var heat := _car.get_node(^"CabinHeat") as HeatSource
	_check(not heat.active, "empty cabin unheated")
	_check(_car.enter(_player), "enter for heating")
	await _frames(3)
	_check(heat.active and heat.kind == HeatSource.Kind.VEHICLE, "active vehicle heat source")
	_close(heat.heat_value, 4.0, "cabin heating value")
	var probe := _player.get_node(^"HeatProbe") as HeatProbe
	_check(probe.heating_sources().has(heat), "real probe finds cabin heat")
	_check(not probe.is_under_eave(), "cabin does not shelter rain")
	_car.exit()
	_check(not heat.active, "driver exit disables heat")
	_player.global_position = _car.global_position
	_car.enter(_player)
	_car.advance(_car.fuel / _resource.fuel_per_second_forward, 1.0, 0.0)
	_check(not heat.active, "no fuel disables heat")
	_car.refuel(50.0)
	_car.take_damage(DamageInfo.new(_car.health - _resource.max_health * _resource.wreck_fraction + 1.0, DamageInfo.Source.COLLISION))
	_check(not heat.active, "wrecked disables heat")
	_car.repair(_resource.max_health * 0.25)
	_check(heat.active, "repair restores heat")

func _immunity() -> void:
	var exposure := AcidExposure.for_body(_player)
	_check(_car.enter(_player), "enter for immunity")
	_check(not exposure.is_physics_processing() and exposure.is_queued_for_deletion(), "old acid exposure stopped")
	var hp := _player.status.health
	for source in [DamageInfo.Source.ZOMBIE, DamageInfo.Source.ACID]:
		_player.take_damage(DamageInfo.new(10.0, source))
		_close(_player.status.health, hp, "creature and acid cannot damage driver")
	_player.take_damage(DamageInfo.new(5.0, DamageInfo.Source.COLLISION))
	_close(_player.status.health, hp - 5.0, "other damage remains effective")
	_car.exit()
	hp = _player.status.health
	_player.take_damage(DamageInfo.new(10.0, DamageInfo.Source.ACID))
	_close(_player.status.health, hp - 10.0, "acid damages after exit")

func _damage_and_death() -> void:
	_check(_car.collision_layer == PhysicsLayers.WORLD and _car.collision_mask == (PhysicsLayers.WORLD | PhysicsLayers.ENEMY), "world collision contract")
	_check(_car.get_node(^"StructureHealth") is StructureHealth, "shared structure health")
	for target in [PhysicsLayers.PLAYER, PhysicsLayers.ENEMY]:
		_check(ProjectileHit.resolve(_car, target) == _car, "both projectile target masks resolve vehicle")
		var before := _car.health
		ProjectileHit.deliver(_car, DamageInfo.new(10.0, DamageInfo.Source.BULLET))
		_close(_car.health, before - 10.0, "projectile damage delivered once")
	_check(_car.enter(_player), "enter before destruction")
	var deaths := [0]
	var explosions := [0]
	_player.died.connect(func(): deaths[0] += 1)
	_car.destroyed.connect(func(_vehicle): explosions[0] += 1)
	_car.take_damage(DamageInfo.new(_car.health, DamageInfo.Source.COLLISION))
	_check(_player.status.health == 0.0 and deaths[0] == 1, "driver follows normal death flow")
	_check(not _player.is_driving() and _car.driver == null, "death clears attachment")
	_check(_player.state_machine.current == _player.state_machine.get_state(PlayerState.DEAD), "driver enters dead state")
	_check(explosions[0] == 1 and _car.is_queued_for_deletion(), "vehicle destroyed exactly once")

func _tree_cleanup() -> void:
	_check(_car.enter(_player), "enter before vehicle removal")
	_host.remove_child(_car)
	_check(not _player.is_driving() and _player.locks.allows(ControlLocks.ALL), "vehicle removal releases driver")
	_host.add_child(_car)
	_player.global_position = _car.global_position
	_check(_car.enter(_player), "vehicle reentry can be driven")
	_host.remove_child(_player)
	_check(_car.driver == null and not _player.is_driving(), "player removal releases attachment")
	_host.add_child(_player)
	_check(_player.locks.allows(ControlLocks.ALL), "reentered player has no stale vehicle lock")

func _exit_blocked() -> void:
	_player.get_node(^"Sprites").hide()
	_check(_car.enter(_player), "enter with hidden sprites")
	var wall := StaticBody2D.new()
	wall.collision_layer = PhysicsLayers.WORLD
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(200, 200)
	collision.shape = rectangle
	wall.add_child(collision)
	wall.position = _car.position
	_host.add_child(wall)
	await _frames(3)
	_check(_car.exit(), "blocked sides still allow exit")
	_check(_player.global_position.is_equal_approx(_car.global_position), "blocked sides use center fallback")
	_check(not _player.get_node(^"Sprites").visible, "previous visibility preserved")

func _entry_reentry() -> void:
	_player.global_position += Vector2(30, 0)
	_check(not _car.enter(_player), "entry range excludes boundary")
	_player.global_position = _car.global_position
	_player.set_input_enabled(false)
	_check(not _car.enter(_player), "disabled player cannot enter")
	_player.set_input_enabled(true)
	var nested := [true]
	_car.driver_changed.connect(func(actor):
		if actor != null:
			nested[0] = _car.exit())
	_check(_car.enter(_player), "entry commits before notification")
	_check(not nested[0] and _car.driver == _player, "observer cannot reenter driver mutation")
	_car.exit()

func _resource_values() -> void:
	_check(_resource.is_valid(), "complete resource is valid")
	_close(_resource.max_health, _expected.health, "maximum health")
	_close(_resource.max_fuel, _expected.fuel, "maximum fuel")
	_close(_resource.wreck_fraction, 0.25, "wrecked fraction")
	_close(_resource.respawn_seconds, 600.0, "respawn duration")
	_check(_resource.direction_columns * _resource.direction_rows == 12, "twelve direction frames")
	_close(_resource.direction_first_degrees, -90.0, "first frame points up")
	var rng := RandomNumberGenerator.new()
	rng.seed = 43
	var seen_health := {}
	var seen_fuel := {}
	for i in range(100):
		var values := _resource.initial_values(rng)
		_check(values.health in [_expected.health, _expected.health - 100.0,
			_expected.health - 200.0], "spawn health set")
		_check(values.fuel in _expected.spawn_fuel, "spawn fuel set")
		seen_health[values.health] = true
		seen_fuel[values.fuel] = true
	_check(seen_health.size() == 3 and seen_fuel.size() == 2, "all spawn choices exercised")

func _forward() -> void:
	_motion.advance(0.25, 1.0, 0.0, true)
	_close(_motion.speed, 62.5, "quarter second acceleration")
	_motion.advance(_expected.top_time - 0.25, 1.0, 0.0, true)
	_close(_motion.speed, _expected.top_speed, "reaches maximum at expected time")
	_motion.advance(5.0, 1.0, 0.0, true)
	_close(_motion.speed, _expected.top_speed, "stays at maximum")
	_close(_motion.velocity.x, _expected.top_speed, "velocity follows straight heading")
	_close(_motion.velocity.y, 0.0, "no straight-line sideways velocity")

func _reverse() -> void:
	_motion.advance(0.3, -1.0, 0.0, true)
	_close(_motion.speed, -75.0, "reverse uses braking acceleration")
	_motion.advance(0.3, -1.0, 0.0, true)
	_close(_motion.speed, -150.0, "reverse maximum at 0.6 seconds")
	_motion.advance(2.0, -1.0, 0.0, true)
	_close(_motion.speed, -150.0, "reverse stays at maximum")
	_close(_motion.velocity.x, -150.0, "backward velocity")
	_motion.reset(0.0)
	_motion.speed = 200.0
	_motion.advance(0.5, -1.0, 0.0, true)
	_close(_motion.speed, 75.0, "brake before reversing")
	_motion.advance(0.3, -1.0, 0.0, true)
	_close(_motion.speed, 0.0, "brake reaches zero")
	_motion.advance(0.2, -1.0, 0.0, true)
	_close(_motion.speed, -50.0, "brake crosses into reverse")
	_motion.advance(0.2, 1.0, 0.0, true)
	_close(_motion.speed, 0.0, "forward brakes backward travel")

func _fuel() -> void:
	_close(_motion.advance(10.0, 1.0, 0.0, true), _expected.forward_fuel, "ten seconds forward fuel")
	_close(_motion.advance(10.0, 0.0, 0.0, true), 0.0, "idle consumes no fuel")
	_close(_motion.advance(10.0, -1.0, 0.0, true), _expected.reverse_fuel, "ten seconds reverse fuel")
	_close(_motion.advance(10.0, 1.0, 0.0, false), 0.0, "stalled throttle consumes no fuel")

func _steering() -> void:
	_motion.speed = 100.0
	_motion.advance(0.1, 1.0, 1.0, true)
	var angle: float = _expected.turn * 0.1 * 125.0 / _expected.top_speed
	_close(rad_to_deg(_motion.heading), angle, "forward steering scales with speed")
	_close(rad_to_deg(_motion.travel_direction), angle, "forward angular drift recovery")
	_motion.reset(0.0)
	_motion.speed = -100.0
	_motion.travel_direction = PI
	_motion.advance(0.1, -1.0, 1.0, true)
	_close(rad_to_deg(_motion.heading), 12.5, "backward control turns nose right")
	_close(rad_to_deg(_motion.travel_direction), 192.5, "reverse recovery tracks backward direction")
	_motion.reset(0.0)
	_motion.advance(0.1, 0.0, 1.0, true)
	_close(_motion.heading, 0.0, "stationary steering does not rotate")

func _stalled() -> void:
	for throttle in [-1.0, 0.0, 1.0]:
		_motion.reset(0.0)
		_motion.speed = 225.0
		_motion.advance(0.1, throttle, 0.0, false)
		_close(_motion.speed, 215.0 if throttle > 0.0 else 205.0, "initial unpowered coasting follows selected profile")
		_motion.advance(2.15 if throttle > 0.0 else 1.025, throttle, 0.0, false)
		_close(_motion.speed, 0.0, "stalled stops")
	_motion.speed = -150.0
	_motion.advance(0.75, -1.0, 0.0, false)
	_close(_motion.speed, 0.0, "stalled reverse stops")
	_motion.speed = 225.0
	_motion.advance(0.05, 0.0, 1.0, false, false)
	_close(_motion.heading, 0.0, "wrecked cannot steer")
	_motion.reset(0.0)
	_motion.speed = 225.0
	_motion.advance(0.05, 0.0, 1.0, false, true)
	_close(rad_to_deg(_motion.heading), 10.0 * 215.0 / _expected.top_speed, "out of fuel steering scales with coasting speed")
	_close(rad_to_deg(_motion.travel_direction), _expected.stalled_drift * 0.05, "stalled drift recovery")

func _fractional() -> void:
	var used := 0.0
	for i in range(600):
		used += _motion.advance(1.0 / 60.0, 1.0, 0.0, true)
	_close(used, _expected.forward_fuel, "fractional forward fuel")
	_close(_motion.speed, _expected.top_speed, "fractional forward speed")
	_motion.reset(deg_to_rad(179.0))
	_motion.speed = 100.0
	_motion.advance(0.1, 1.0, 1.0, true)
	_close(rad_to_deg(_motion.travel_direction), 179.0 + _expected.turn * 0.1 * 125.0 / _expected.top_speed, "drift recovery crosses angle wrap")

func _invalid() -> void:
	var saved := _resource.max_fuel
	var invalid := _resource.duplicate(true) as VehicleResource
	invalid.max_fuel = NAN
	_check(not invalid.is_valid(), "non-finite resource rejected")
	_close(_resource.max_fuel, saved, "invalid copy leaves shared resource unchanged")
	invalid = _resource.duplicate(true) as VehicleResource
	invalid.spawn_fuel_choices = [INF]
	_check(not invalid.is_valid(), "invalid spawn value rejected")
	for seconds in [0.0, -1.0, INF, NAN]:
		_close(_motion.advance(seconds, 1.0, 0.0, true), 0.0, "invalid time consumes nothing")
		_close(_motion.speed, 0.0, "invalid time does not move")
	_close(_motion.advance(1.0, NAN, 0.0, true), 0.0, "non-finite throttle rejected")
	_close(_motion.speed, 0.0, "bad throttle leaves motion unchanged")

func _coasting_profile() -> void:
	_motion.advance(0.001, 1.0, 0.0, true)
	_motion.speed = 225.0
	_motion.advance(0.1, 0.0, 0.0, true)
	_close(_motion.speed, 205.0, "released accelerator coasts at two hundred pixels per second squared")
	_motion.advance(1.025, 0.0, 0.0, true)
	_close(_motion.speed, 0.0, "coasting stops without crossing zero")
	_motion.advance(0.001, 1.0, 0.0, true)
	_motion.speed = 100.0
	_motion.advance(0.1, 1.0, 0.0, false)
	_close(_motion.speed, 90.0, "held accelerator retains drive profile after power loss")
	_motion.advance(0.1, 0.0, 0.0, false)
	_close(_motion.speed, 70.0, "release selects stronger coasting profile")
	_motion.advance(0.001, -1.0, 0.0, true)
	_motion.speed = -100.0
	_motion.advance(0.1, 0.0, 0.0, false)
	_close(_motion.speed, -80.0, "backward coasting approaches zero at the release rate")

func _steering_speed_scale() -> void:
	for side in [-1.0, 1.0]:
		_motion.reset(0.0)
		_motion.speed = 100.0
		_motion.advance(0.1, 1.0, side, true)
		var forward_angle: float = side * _expected.turn * 0.1 * 125.0 / _expected.top_speed
		_close(rad_to_deg(_motion.heading), forward_angle, "forward steering scales with updated speed")
		_motion.reset(0.0)
		_motion.speed = -100.0
		_motion.advance(0.1, -1.0, side, true)
		_close(rad_to_deg(_motion.heading), side * 12.5, "backward controls turn the nose in the same direction")
		_close(_motion.velocity.dot(Vector2.from_angle(_motion.heading)), -125.0, "backward velocity follows recovered axis")
		_motion.reset(0.0)
		_motion.speed = _expected.top_speed
		_motion.advance(0.1, 1.0, side, true)
		_close(rad_to_deg(_motion.heading), side * _expected.turn * 0.1, "maximum speed uses full steering rate")

func _sustained_turn() -> void:
	for side in [-1.0, 1.0]:
		_motion.reset(0.0)
		_motion.speed = _expected.top_speed
		for frame in range(300):
			_motion.advance(1.0 / 60.0, 1.0, side, true)
		var gap := absf(rad_to_deg(angle_difference(_motion.heading, _motion.travel_direction)))
		_close(gap, 87.91666666666667 if _resource.key == &"uaz" else 0.0, "five second turn stays within drift recovery boundary")
		_check(_motion.velocity.dot(Vector2.from_angle(_motion.heading)) > 0.0, "forward travel stays in the nose half plane")
		_motion.advance(1.0, 1.0, 0.0, true)
		_close(angle_difference(_motion.heading, _motion.travel_direction), 0.0, "released steering recovers travel axis")

func _engine_pitch() -> void:
	_check(_car.enter(_player), "enter before pitch test")
	_car.advance(0.6, -1.0, 0.0)
	_close(_car.motion.speed, -150.0, "backward speed reaches its limit")
	_close(_car.get_node(^"Engine").pitch_scale, 2.0, "backward maximum pitch")
	_car.advance(0.1, 0.0, 0.0)
	_close(_car.get_node(^"Engine").pitch_scale, 1.0 + 130.0 / 150.0, "coasting retains backward pitch denominator")
	_car.motion.reset(0.0)
	_car.advance(_expected.top_time, 1.0, 0.0)
	_close(_car.get_node(^"Engine").pitch_scale, 2.0, "forward maximum pitch")

func _fuel_coasting_profile() -> void:
	_check(_car.enter(_player), "enter before partial fuel test")
	_car.advance(_car.fuel / _resource.fuel_per_second_forward, 1.0, 0.0)
	_car.motion.reset(0.0)
	_car.refuel(_resource.fuel_per_second_forward * 0.25)
	_car.advance(0.35, 1.0, 0.0)
	_close(_car.fuel, 0.0, "partial powered interval exhausts fuel")
	_close(_car.motion.speed, 52.5, "fuel boundary retains forward coasting rate")
	_car.advance(0.1, 1.0, 0.0)
	_close(_car.motion.speed, 42.5, "held empty accelerator continues prior coasting rate")
	_car.advance(0.1, 0.0, 0.0)
	_close(_car.motion.speed, 22.5, "released empty accelerator uses release coasting rate")

func _unoccupied_coasting_profile() -> void:
	for direction in [1.0, -1.0]:
		_player.global_position = _car.global_position
		_check(_car.enter(_player), "enter before unoccupied coasting")
		_car.advance(0.001, direction, 0.0)
		_car.motion.speed = direction * 100.0
		_check(_car.exit(), "exit preserves moving vehicle")
		_car.advance(0.1, direction, 1.0)
		_close(_car.motion.speed, 90.0 if direction > 0.0 else -97.5, "unoccupied coasting retains last drive profile")
		_close(_car.motion.heading, 0.0, "unoccupied vehicle ignores steering")

func _close(actual: float, expected: float, message: String) -> void:
	_check(absf(actual - expected) < 0.00001, "%s: actual=%s expected=%s" % [message, actual, expected])

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		print("FAIL %s %s" % [_case_name, message])
