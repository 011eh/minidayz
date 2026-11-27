class_name CasualRespawnController
extends Node

signal respawn_finished(player: Player)

enum State { IDLE, PREPARING, WAITING, SETTLING, FAILED }

const RELOCATION_SECONDS := 3.0
const SETTLE_SECONDS := 0.2
const FADE_OUT_SECONDS := 2.0
const FADE_HOLD_SECONDS := 1.0

var _world: GameWorld
var _player: Player
var _world_bindings := SignalBindings.new()
var _player_bindings := SignalBindings.new()
var _rng := RandomNumberGenerator.new()
var _count := 0
var _state := State.IDLE
var _remaining := 0.0
var _elapsed := 0.0
var _clock_error := 0.0
var _collision_layer := 0
var _collision_mask := 0
var _collision_suspended := false
var _fade_remaining := 0.0
var _veil := ColorRect.new()

var respawn_count: int:
	get: return _count
var respawning: bool:
	get: return _state != State.IDLE
var remaining: float:
	get: return _remaining + (SETTLE_SECONDS if _state == State.WAITING else 0.0)

func setup(world: GameWorld) -> void:
	_world = world
	_rng.seed = hash([world.ground.world_seed, world.ground.level, "casual_respawn"])
	var layer := CanvasLayer.new()
	layer.name = &"RespawnFade"
	layer.layer = 6
	add_child(layer)
	layer.add_child(_veil)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.hide()
	_world_bindings.bind(world.player_bound, _bind_player)
	_bind_player(world.player)

func _bind_player(actor: Player) -> void:
	if actor == _player:
		return
	_cancel()
	if is_instance_valid(_player):
		_player.status.preserve_vitamins_on_death = false
	_player_bindings.clear()
	_player = actor
	if WorldActionContext.is_live(actor):
		actor.status.preserve_vitamins_on_death = true
		_player_bindings.bind(actor.died, _on_died)

func _on_died() -> void:
	if _state != State.IDLE or not _bound() or not _world.is_world_ready:
		return
	_state = State.PREPARING
	_player.locks.set_locked(self, ControlLocks.ALL, true)
	_prepare_respawn.call_deferred()

func _prepare_respawn() -> void:
	if _state != State.PREPARING or not _bound() or _player.status.health > 0.0:
		return
	if _player.is_driving():
		_player.vehicle.exit()
	if not _world.bunker_host.return_dead_player_to_surface(_player):
		_fail("Respawn stopped because the current location could not be left.")
		return
	_world.inventory_ui.close_inventory()
	_world.perk_panel.close()
	_world.minimap.close()
	if not _player.inventory.drop_all_on_death():
		_fail("Respawn stopped because the equipment could not be dropped completely.")
		return
	_collision_layer = _player.collision_layer
	_collision_mask = _player.collision_mask
	_collision_suspended = true
	_player.collision_layer = 0
	_player.collision_mask = 0
	_player.halt()
	_state = State.WAITING
	_remaining = RELOCATION_SECONDS
	_elapsed = 0.0
	_clock_error = 0.0
	_veil.color = Color(0, 0, 0, 0)
	_veil.show()

func _physics_process(seconds: float) -> void:
	tick(seconds)

func tick(seconds: float) -> void:
	if not is_finite(seconds) or seconds < 0.0 or not _bound() or not can_process() \
			or not _world.can_process() or not _player.can_process():
		return
	if _state == State.IDLE:
		_fade_remaining = maxf(0.0, _fade_remaining - seconds)
		_veil.color.a = minf(1.0, _fade_remaining / FADE_OUT_SECONDS)
		_veil.visible = _fade_remaining > 0.0
		return
	if _player.status.health > 0.0:
		_cancel()
		return
	var adjusted := seconds - _clock_error
	var end := _elapsed + adjusted
	_clock_error = (end - _elapsed) - adjusted
	if _state in [State.WAITING, State.SETTLING]:
		_player.status.advance_dead_effects(minf(end, RELOCATION_SECONDS + SETTLE_SECONDS) \
			- minf(_elapsed, RELOCATION_SECONDS + SETTLE_SECONDS))
	_elapsed = end
	while _state in [State.WAITING, State.SETTLING]:
		var deadline := RELOCATION_SECONDS + (SETTLE_SECONDS if _state == State.SETTLING else 0.0)
		_remaining = maxf(0.0, deadline - _elapsed)
		if _state == State.WAITING:
			_veil.color.a = 1.0 - _remaining / RELOCATION_SECONDS
		if _remaining > 0.0:
			return
		if _state == State.WAITING:
			_restore_collision()
			var position := _world._find_spawn_position(_rng)
			if not position.is_finite():
				_fail("There is no valid respawn position on this map.")
				return
			_player.global_position = position
			_player.reset_physics_interpolation()
			_world._configure_player_camera()
			_state = State.SETTLING
			_remaining = SETTLE_SECONDS
		else:
			if not _player.revive_casual():
				_fail("Respawn stopped because the player state could not be restored.")
				return
			_state = State.IDLE
			_count += 1
			_player.locks.remove_lock(self)
			_player.set_input_enabled(true)
			_fade_remaining = FADE_HOLD_SECONDS + FADE_OUT_SECONDS
			respawn_finished.emit(_player)
			_save_respawn.call_deferred()
			return

func _bound() -> bool:
	return WorldActionContext.is_live(self) and WorldActionContext.is_live(_world) \
		and WorldActionContext.is_live(_player) and _world.is_ancestor_of(_player) \
		and _world.player == _player

func _restore_collision() -> void:
	if _collision_suspended and WorldActionContext.is_live(_player):
		_player.collision_layer = _collision_layer
		_player.collision_mask = _collision_mask
	_collision_suspended = false

func _cancel() -> void:
	_restore_collision()
	if is_instance_valid(_player):
		_player.locks.remove_lock(self)
	_state = State.IDLE
	_remaining = 0.0
	_fade_remaining = 0.0
	_veil.hide()

func _fail(message: String) -> void:
	_restore_collision()
	_state = State.FAILED
	_remaining = 0.0
	_veil.hide()
	if WorldActionContext.is_live(_player):
		_player.locks.remove_lock(self)
		_player.show_message(message, &"warning")

func _save_respawn() -> void:
	if _bound() and _state == State.IDLE and _player.status.health > 0.0 and get_tree().current_scene == _world:
		if SaveSystem.save_slot(SaveSystem.active_slot) != OK:
			_player.show_message(SaveSystem.last_message, &"warning")

func to_dict() -> Dictionary:
	return {"rng": SaveRecord.rng_to_dict(_rng), "respawn_count": _count} if _state == State.IDLE else {}

static func valid_record(data: Dictionary) -> bool:
	return data.size() == 2 and SaveRecord.valid_rng(data.get("rng")) \
		and SaveRecord.integer(data.get("respawn_count"), 0, SaveRecord.MAX_SAFE_JSON_INTEGER)

func from_dict(data: Dictionary) -> bool:
	if _world == null or _world.is_world_ready or _state != State.IDLE or not valid_record(data):
		return false
	SaveRecord.restore_rng(_rng, data.rng)
	_count = int(data.respawn_count)
	return true

func _exit_tree() -> void:
	_restore_collision()
