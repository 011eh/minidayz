class_name PlayerAnimator
extends Node

const IDLE_PATHS := [ &"parameters/Idle/0/blend_position", &"parameters/Idle/1/blend_position", &"parameters/Idle/2/blend_position" ]
const RUN_PATHS := [ &"parameters/Run/WeaponState/0/blend_position", &"parameters/Run/WeaponState/1/blend_position", &"parameters/Run/WeaponState/2/blend_position" ]
const AIM_PATHS := [ &"parameters/Aim/0/blend_position", &"parameters/Aim/1/blend_position" ]

@export var tree: AnimationTree
@export var player: Player
@onready var playback := tree.get(&"parameters/playback") as AnimationNodeStateMachinePlayback

var _working := false

func show_pose(action: StringName, slot: PlayerInventory.EquipmentType, direction: Vector2, restart := false) -> void:
	if _working and player.status.health > 0.0:
		play_action(&"Work")
		return
	_select_weapon(slot)
	var index := _weapon_index(slot)
	match action:
		PlayerState.IDLE:
			tree.set(IDLE_PATHS[index], direction)
		PlayerState.RUN:
			tree.set(RUN_PATHS[index], direction)
		PlayerState.AIM:
			if index < AIM_PATHS.size():
				tree.set(AIM_PATHS[index], direction)
		PlayerState.MELEE_ATTACK:
			tree.set(&"parameters/MeleeAttack/blend_position", direction)
	if restart:
		playback.start(action)
	elif playback.get_current_node() != action:
		playback.travel(action)

func refresh_weapon(_slot: PlayerInventory.EquipmentType) -> void:
	var slot := player.weapon_hands.held_slot
	_select_weapon(slot)
	tree.set(IDLE_PATHS[_weapon_index(slot)], player.last_direction)

func play_death() -> void:
	playback.start(&"dead")

func play_action(action: StringName, restart := false) -> void:
	if _working and player.status.health > 0.0:
		action = &"Work"
	if restart:
		playback.start(action)
	else:
		playback.travel(action)

func set_working(active: bool) -> void:
	if _working == active:
		return
	_working = active
	if player.status.health <= 0.0:
		return
	if active:
		play_action(&"Work", true)
	else:
		show_pose(PlayerState.IDLE, player.weapon_hands.held_slot, player.last_direction, true)

func _select_weapon(slot: PlayerInventory.EquipmentType) -> void:
	var index := _weapon_index(slot)
	tree.set(&"parameters/Idle/blend_position", index)
	tree.set(&"parameters/Run/WeaponState/blend_position", index)
	if index < AIM_PATHS.size():
		tree.set(&"parameters/Aim/blend_position", index)

func _weapon_index(slot: PlayerInventory.EquipmentType) -> int:
	match slot:
		PlayerInventory.EquipmentType.MAIN_WEAPON:
			return 0
		PlayerInventory.EquipmentType.PISTOL:
			return 1
	return 2
