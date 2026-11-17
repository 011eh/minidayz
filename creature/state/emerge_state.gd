class_name CreatureEmergeState
extends CreatureState

var _emerging := false

func enter(_params: Dictionary) -> void:
	_emerging = true
	creature.stop()
	var frames := creature.sprite.sprite_frames
	var anim := _anim()
	if frames == null or not frames.has_animation(anim) or frames.get_animation_loop_mode(anim) != SpriteFrames.LOOP_NONE \
			or frames.get_animation_speed(anim) <= 0.0 or frames.get_frame_count(anim) == 0:
		push_warning("出土动画 %s 缺失、循环或不能播放，直接恢复行动" % anim)
		call_deferred("_on_animation_finished")
		return
	creature.sprite.animation_finished.connect(_on_animation_finished)
	creature.sprite.play(anim)

func exit() -> void:
	_emerging = false
	if creature.sprite.animation_finished.is_connected(_on_animation_finished):
		creature.sprite.animation_finished.disconnect(_on_animation_finished)

func can_take_damage() -> bool:
	return false

func physics_update(_delta: float) -> void:
	creature.stop()

func _on_animation_finished() -> void:
	if not _emerging:
		return
	creature.collision_layer = PhysicsLayers.ENEMY
	if creature.skin != null and creature.skin.frames != null:
		creature.sprite.sprite_frames = creature.skin.frames
	if creature.target != null:
		creature.face(creature.target.global_position - creature.global_position)
	creature.reset_think()
	finished.emit(&"Idle")

func _anim() -> String:
	var hidden := creature.state_machine.get_state(&"Hidden") as CreatureHiddenState
	return "jump" + hidden.variant

func animation(_owner_creature: CreatureBody) -> String:
	return _anim()
