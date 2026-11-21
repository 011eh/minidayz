class_name PlayerState
extends State

const IDLE := &"Idle"
const RUN := &"Run"
const MELEE_ATTACK := &"MeleeAttack"
const AIM := &"Aim"
const DEAD := &"Dead"

var player: Player
var machine: PlayerStateMachine

func setup(context: Node) -> void:
	player = context as Player
	assert(player != null, "玩家状态需要玩家上下文")

func can_enter() -> bool:
	return player.status.health > 0.0
