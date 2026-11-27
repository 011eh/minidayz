class_name Player
extends CharacterBody2D

signal control_permission_changed
signal died
signal message_requested(message: String, tone: StringName)
signal vehicle_changed(vehicle: Node)

var message_text := InterfaceMessage.new("")
var _message_depth := 0

const BLOCK_POPUP := preload("res://character/player/block_popup.tscn")

@onready var status := $Status as PlayerStatus
@onready var damage_receiver := $DamageReceiver as PlayerDamageReceiver
@onready var ranged_firer := $RangedFirer as RangedFirer
@onready var melee_attacker := $MeleeHitbox as MeleeAttacker
@onready var inventory := $Inventory as PlayerInventory
@onready var state_machine := $StateMachine as PlayerStateMachine
@onready var detection_area := $DetectionArea as PlayerDetectionArea
@onready var item_drop_target := $ItemDropTarget as ItemDropTarget
@onready var weapon_hands := $WeaponHands as WeaponHands
@onready var animator := $Animator as PlayerAnimator
@onready var locks := $ControlLocks as ControlLocks
@onready var speed_modifiers := $SpeedModifiers as SpeedModifiers
@onready var progression := $Progression as PlayerProgression
# Keep the engine base type to avoid a static script dependency cycle.
@onready var action_progress := $ActionProgress as ProgressBar
@onready var floating_log := $FloatingLog as Node
@onready var deploy_controller := $DeployController as Node
@onready var plant_controller := $PlantController as Node

var last_direction := Vector2.ZERO
var direction := Vector2.ZERO
var approach_target: InteractionArea
var approach_revision := 0
var _stuck_seconds := 0.0
var _input_enabled := true
var _coastal_bind_remaining := 0.0
var _vehicle: Node
var _vehicle_state := {}
var _restoring_record := false
var _binding_saved_action := false
var _character_id := CharacterProfile.WHITE_ID
var _character_started := false
var _starting_character := false
var character_id: int:
	get: return _character_id
var vehicle: Node:
	get:
		return _vehicle if is_instance_valid(_vehicle) else null
var input_enabled: bool:
	get:
		return _input_enabled
var weapon_state: PlayerStateMachine.WeaponState:
	get:
		match weapon_hands.held_slot:
			PlayerInventory.EquipmentType.MAIN_WEAPON:
				return PlayerStateMachine.WeaponState.MAIN_WEAPON
			PlayerInventory.EquipmentType.PISTOL:
				return PlayerStateMachine.WeaponState.PISTOL
		return PlayerStateMachine.WeaponState.MELEE_WEAPON

func _enter_tree() -> void:
	_bind_coastal_fishing.call_deferred()

func _bind_coastal_fishing() -> void:
	if is_inside_tree() and not is_queued_for_deletion():
		CoastalFishing.for_context(self)

func _ready() -> void:
	inventory.item_actions.register_provider(PlayerWorldActionProviders.WaterFill.new())
	inventory.item_actions.register_provider(PlayerWorldActionProviders.Fishing.new())
	var raw_food := PlayerWorldActionProviders.RawFood.new()
	raw_food.fireplace_query = Campfire.find_burning
	inventory.item_actions.register_provider(raw_food)
	inventory.item_actions.register_provider(DeployProvider.new())
	inventory.item_actions.register_provider(PlayerWorldActionProviders.CampfireLighting.new())
	inventory.item_actions.register_provider(PlayerWorldActionProviders.Planting.new())
	inventory.item_actions.register_provider(VehicleMaintenanceProvider.new())
	plant_controller.vehicle_query = _actor_is_driving
	progression.speed_effects_changed.connect(_sync_progression_speed)
	_sync_progression_speed()
	state_machine.setup(self)
	locks.changed.connect(_on_locks_changed)
	weapon_hands.held_weapon_changed.connect(animator.refresh_weapon)
	inventory.equipment_changed.connect($Sprites.set_texture)
	item_drop_target.player = self
	inventory.world_drop = item_drop_target.drop_items
	inventory.world_drop_available = item_drop_target.can_drop_items
	status.died.connect(_on_died)
	status.item_use_state_changed.connect(_on_item_use_changed)
	damage_receiver.hit_taken.connect(_on_hit_taken)
	damage_receiver.hit_blocked.connect(_on_hit_blocked)
	$BulletHitbox.body = self
	if status.health <= 0.0:
		state_machine.transition_to(PlayerState.DEAD)
	else:
		state_machine.transition_to(PlayerState.IDLE)
	_on_item_use_changed(not status.can_use_item())

func _physics_process(delta: float) -> void:
	speed_modifiers.advance(delta)
	_coastal_bind_remaining -= delta
	if _coastal_bind_remaining <= 0.0:
		_coastal_bind_remaining = 1.0
		_bind_coastal_fishing()
	if not locks.allows(ControlLocks.MOVE):
		halt()
	state_machine.physics_update(delta)
	if not locks.allows(ControlLocks.MOVE):
		halt()
		return
	if direction != Vector2.ZERO:
		clear_approach()
	elif _has_live_approach():
		direction = global_position.direction_to(approach_target.global_position)
	var speed := movement_speed()
	if speed <= 0.0:
		velocity = Vector2.ZERO
	elif direction != Vector2.ZERO:
		last_direction = direction
		velocity = velocity.move_toward(direction * speed, speed * 5.0 * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, speed * 4.0 * delta)
	move_and_slide()
	if _has_live_approach() and speed > 0.0:
		_track_approach_progress(delta, get_real_velocity().length(), speed)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and cancel_current_action():
		get_viewport().set_input_as_handled()

func show_message(message: String, tone: StringName = &"neutral", values: Array = []) -> void:
	var previous_message := message_text
	_message_depth += 1
	message_text = InterfaceMessage.new(message, values)
	message_requested.emit(message_text.source_text(), tone)
	_message_depth -= 1
	if _message_depth > 0:
		message_text = previous_message

func can_cancel_action() -> bool:
	if not input_enabled or status.health <= 0.0 or not status.action_runner.active:
		return false
	var cancellable: Variant = status.to_dict().action.get("cancellable")
	return cancellable is bool and cancellable

func cancel_current_action() -> bool:
	if not can_cancel_action():
		return false
	status.cancel_action()
	return true

func _track_approach_progress(delta: float, actual_speed: float, intended_speed: float) -> void:
	_stuck_seconds = _stuck_seconds + delta if actual_speed < intended_speed * CreatureBody.STUCK_PROGRESS else 0.0
	if _stuck_seconds >= CreatureBody.STUCK_SECONDS:
		halt()

func get_input_direction() -> void:
	direction = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down") if locks.allows(ControlLocks.MOVE) else Vector2.ZERO

func is_moving() -> bool:
	return velocity != Vector2.ZERO

func direction_to_mouse() -> Vector2:
	last_direction = global_position.direction_to(get_global_mouse_position())
	return last_direction

func can_control() -> bool:
	if is_driving():
		return locks.allows_except(vehicle, ControlLocks.MOVE | ControlLocks.INTERACT | ControlLocks.ITEMS)
	return locks.allows(ControlLocks.MOVE | ControlLocks.INTERACT | ControlLocks.ITEMS)

func set_input_enabled(value: bool) -> void:
	_input_enabled = value
	($ControlLocks as ControlLocks).set_locked(self, ControlLocks.ALL, not value)

func approach(target: InteractionArea) -> void:
	clear_approach()
	if locks.allows(ControlLocks.MOVE | ControlLocks.INTERACT) and is_instance_valid(target) \
			and not target.is_queued_for_deletion() and target.can_interact():
		approach_target = target

func clear_approach() -> void:
	approach_target = null
	_stuck_seconds = 0.0
	approach_revision += 1

func halt() -> void:
	direction = Vector2.ZERO
	velocity = Vector2.ZERO
	clear_approach()

func _has_live_approach() -> bool:
	if is_instance_valid(approach_target) and not approach_target.is_queued_for_deletion() and approach_target.can_interact():
		return true
	if approach_target != null:
		clear_approach()
	return false

func set_speed_modifier(source: Object, additive_speed: float) -> void:
	speed_modifiers.set_modifier(source, additive_speed)

func remove_speed_modifier(source: Object) -> void:
	speed_modifiers.remove_modifier(source)

func apply_slow(source: Node, factor: float, seconds: float) -> bool:
	if status.health <= 0.0 or not speed_modifiers.set_slow(source, factor, seconds):
		return false
	velocity = velocity.limit_length(movement_speed())
	return true

func movement_speed() -> float:
	return speed_modifiers.apply(status.speed)

func _sync_progression_speed() -> void:
	set_speed_modifier(progression, PlayerProgression.RUNNER_SPEED_BONUS if progression.has_perk(&"runner") else 0.0)
	set_speed_modifier(progression.energy_boost_source, PlayerProgression.ENERGY_SPEED_BONUS if progression.energy_boost_remaining > 0.0 else 0.0)

func take_damage(info: DamageInfo) -> void:
	if is_driving() and info != null and (info.source in [DamageInfo.Source.ZOMBIE, DamageInfo.Source.ACID] \
			or (info.source == DamageInfo.Source.MELEE and info.attacker is CreatureBody)):
		return
	damage_receiver.take_damage(info)

func is_driving() -> bool:
	return vehicle != null

func _actor_is_driving(actor: Node) -> bool:
	return actor is Player and actor.is_driving()

func attach_vehicle(value: Node) -> bool:
	if is_driving() or not WorldActionContext.belongs_to(value, self) or status.health <= 0.0:
		return false
	_vehicle_state = {"layer": collision_layer, "mask": collision_mask,
		"sprites": $Sprites.visible, "hitbox_layer": $BulletHitbox.collision_layer,
		"hitbox_mask": $BulletHitbox.collision_mask, "held_slot": weapon_hands.held_slot,
		"sensor_layer": $HeatProbe.collision_layer}
	_vehicle = value
	collision_layer = 0
	collision_mask = 0
	$BulletHitbox.collision_layer = 0
	$BulletHitbox.collision_mask = 0
	$HeatProbe.collision_layer = 0
	$Sprites.hide()
	for child in get_children():
		if child is AcidExposure:
			child.set_physics_process(false)
			child.queue_free()
	halt()
	locks.set_locked(value, ControlLocks.MOVE | ControlLocks.COMBAT | ControlLocks.INTERACT, true)
	vehicle_changed.emit(value)
	return true

func detach_vehicle(value: Node) -> void:
	if _vehicle != value or _vehicle_state.is_empty():
		return
	var saved := _vehicle_state
	_vehicle_state = {}
	_vehicle = null
	collision_layer = saved.layer
	collision_mask = saved.mask
	$BulletHitbox.collision_layer = saved.hitbox_layer
	$BulletHitbox.collision_mask = saved.hitbox_mask
	$HeatProbe.collision_layer = saved.sensor_layer
	$Sprites.visible = saved.sprites
	locks.remove_lock(value)
	weapon_hands.set_held(saved.held_slot)
	halt()
	vehicle_changed.emit(null)

func _on_locks_changed() -> void:
	if not locks.allows(ControlLocks.MOVE):
		halt()
	elif not locks.allows(ControlLocks.INTERACT):
		_cancel_approach()
	control_permission_changed.emit()

func _cancel_approach() -> void:
	if approach_target != null:
		halt()
	else:
		clear_approach()

func _on_item_use_changed(using_item: bool) -> void:
	locks.set_locked(status, ControlLocks.ALL, using_item)
	animator.set_working(status.action_runner.active and status.to_dict().action.get("kind") != "item")

func _on_hit_taken(_info: DamageInfo, _health_lost: float) -> void:
	$Camera2D.shake()

func _on_hit_blocked(_info: DamageInfo) -> void:
	if not is_inside_tree() or get_parent() == null:
		return
	var shield := BLOCK_POPUP.instantiate() as Sprite2D
	shield.position = (get_parent() as Node2D).to_local(global_position + Vector2(0, -32))
	get_parent().add_child(shield)

func _on_died() -> void:
	if state_machine.current == state_machine.get_state(PlayerState.DEAD):
		return
	_input_enabled = false
	state_machine.transition_to(PlayerState.DEAD)
	died.emit()

func to_dict() -> Dictionary:
	var fishing := inventory.item_actions.providers.filter(func(provider): return provider is FishingProvider)
	return {"character_id": character_id, "position": [global_position.x, global_position.y],
		"facing": [last_direction.x, last_direction.y], "held_slot": int(weapon_hands.held_slot),
		"inventory": inventory.data.to_dict(), "status": status.to_dict(),
		"progression": progression.to_dict(), "fishing": fishing[0].to_dict()}

func from_dict(record: Dictionary, resolve_action: Callable = Callable()) -> bool:
	if _restoring_record or _starting_character or not is_node_ready() or is_driving() or not status.can_restore() or not progression.can_restore() \
			or not plant_controller.can_restore_action() or not deploy_controller.can_restore_action():
		return false
	_restoring_record = true
	var prepared := PlayerRecord.prepare(record, progression.catalog)
	if prepared == null:
		_restoring_record = false
		return false
	if not inventory.can_replace_data(prepared.inventory):
		_restoring_record = false
		return false
	var action: Dictionary = prepared.data.status.action
	if not action.is_empty() and action.kind != "item" and not resolve_action.is_valid():
		_restoring_record = false
		return false
	var input_before := input_enabled
	set_input_enabled(false)
	_character_id = prepared.data.character_id
	_character_started = true
	($Sprites/Skin as Sprite2D).texture = CharacterProfile.for_id(character_id).skin
	if not inventory.replace_data(prepared.inventory):
		set_input_enabled(input_before)
		_restoring_record = false
		return false
	var fishing := inventory.item_actions.providers.filter(func(provider): return provider is FishingProvider)
	fishing[0].from_dict(prepared.data.fishing)
	global_position = Vector2(prepared.data.position[0], prepared.data.position[1])
	last_direction = Vector2(prepared.data.facing[0], prepared.data.facing[1])
	halt()
	weapon_hands.set_held(int(prepared.data.held_slot))
	# A failed world-action binding leaves this staged player locked for the caller to discard.
	if not status.from_dict(prepared.data.status, _resolve_saved_action.bind(resolve_action)):
		_restoring_record = false
		return false
	progression.from_dict(prepared.data.progression)
	state_machine.transition_to(PlayerState.DEAD if status.health <= 0.0 else PlayerState.IDLE)
	if status.health > 0.0:
		animator.show_pose(PlayerState.IDLE, weapon_hands.held_slot, last_direction, true)
	set_input_enabled(input_before and status.health > 0.0)
	_restoring_record = false
	return true

func start_character(id: int) -> bool:
	if _starting_character or _restoring_record or _character_started or not WorldActionContext.is_live(self) \
			or not is_node_ready() or status.health <= 0.0 or status.action_runner.active or is_driving() \
			or not progression.can_restore() or not item_drop_target.can_drop_items():
		return false
	var profile := CharacterProfile.for_id(id)
	if profile == null or profile.skin == null or profile.character_id != id:
		return false
	for slot in range(PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EQUIPMENT_SLOT_NUMBER):
		if inventory.equipment_slots[slot] != null:
			return false
	var pocket := inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear
	if pocket == null or pocket.slots.any(func(item): return item != null) \
			or not progression.to_dict().learned.is_empty() or progression.display_experience() != 0:
		return false
	var items := profile.create_items()
	if items.size() != profile.starting_items.size():
		return false
	for perk in profile.perks:
		if not progression.catalog.has(perk):
			return false
	_starting_character = true
	_character_started = true
	_character_id = id
	($Sprites/Skin as Sprite2D).texture = profile.skin
	for index in range(items.size()):
		if not WorldActionContext.is_live(self):
			return false
		var item := items[index]
		var stored := inventory.put_to_slot(item, [pocket]) if profile.starting_items[index].in_pocket else inventory.store_item(item)
		if not stored and not item_drop_target.drop_item(item, global_position):
			_starting_character = false
			return false
	for perk in profile.perks:
		if not WorldActionContext.is_live(self) or not progression.grant_perk(perk):
			_starting_character = false
			return false
	for slot in [PlayerInventory.EquipmentType.MAIN_WEAPON, PlayerInventory.EquipmentType.PISTOL]:
		if inventory.equipment_slots[slot] != null:
			weapon_hands.set_held(slot)
			break
	_starting_character = false
	return true

func revive_casual() -> bool:
	if not WorldActionContext.is_live(self) or not GameConfig.mode_profile.casual_respawn \
			or status.health > 0.0 or is_driving() or not inventory.can_replace_data(inventory.data):
		return false
	var pocket := inventory.equipment_slots[PlayerInventory.EquipmentType.PLAYER_SLOT] as Gear
	if pocket.slots.any(func(item): return item != null):
		return false
	for type in range(PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EQUIPMENT_SLOT_NUMBER):
		if inventory.equipment_slots[type] != null:
			return false
	var renewed := InventoryData.new()
	renewed.equipment_slots[PlayerInventory.EquipmentType.CLOTHES] = preload("res://item/res/gear/tshirt.tres").create_instance()
	renewed.equipment_slots[PlayerInventory.EquipmentType.PANTS] = preload("res://item/res/gear/jeans.tres").create_instance()
	var record := to_dict()
	record.inventory = renewed.to_dict()
	record.held_slot = PlayerInventory.EquipmentType.MELEE_WEAPON
	record.status.values.merge({"health": 100.0, "hunger": 50.0, "thirst": 50.0, "temperature": 50.0,
		"is_sick": false, "is_bleeding": false, "bleed_remaining": 0.0}, true)
	record.status.action = {}
	return from_dict(record)

func can_bind_saved_action() -> bool:
	return _restoring_record and _binding_saved_action and not input_enabled and not status.action_runner.active

func _resolve_saved_action(action: Dictionary, resolver: Callable) -> Dictionary:
	if not resolver.is_valid():
		return {}
	_binding_saved_action = true
	var callbacks: Variant = resolver.call(action)
	_binding_saved_action = false
	return callbacks if callbacks is Dictionary else {}
