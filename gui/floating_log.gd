class_name FloatingLog
extends Node

signal message_shown(message: String, tone: StringName)

const TEXT_STYLE: LabelSettings = preload("res://gui/theme/compact_text.tres")
const TONES := {&"success": Color.GREEN, &"failure": Color.RED, &"info": Color.YELLOW, &"neutral": Color.WHITE}
const MAX_LINES := 2
const HEAD_OFFSET := 25.0
const LINE_SPACING := 14.0
const FADE_IN_SECONDS := 0.5
const WORLD_HOLD_SECONDS := 5.0
const CENTRAL_HOLD_SECONDS := 2.0
const FADE_SECONDS := 1.0
const CENTRAL_SPEED := 24.0
const OLD_CENTRAL_SPEED := 48.0
const CONSUMPTION_MESSAGES := {
	RawFoodProvider.PROJECT_RABBIT_MEAT: "I've eaten Raw steak.",
	RawFoodProvider.PROJECT_RAW_STEAK: "I've eaten Raw steak.",
	RawFoodProvider.PROJECT_HERRING: "I've eaten Raw steak.",
	RawFoodProvider.PROJECT_PERCH: "I've eaten Raw steak.",
	RawFoodProvider.PROJECT_RUFFE: "I've eaten Raw steak.",
	RawFoodProvider.PROJECT_SALMON: "I've eaten Raw steak.",
	RawFoodProvider.PROJECT_COOKED_RABBIT_MEAT: "I've used Cooked steak.",
	RawFoodProvider.PROJECT_COOKED_STEAK: "I've used Cooked steak.",
	RawFoodProvider.PROJECT_SMALL_FISH_FILLET: "I've used Cooked steak.",
	RawFoodProvider.PROJECT_BIG_FISH_FILLET: "I've used Cooked steak.",
}

var actor: Node2D
var _inventory_open := false
var _messages: Array[Dictionary] = []
var _bindings := SignalBindings.new()
@onready var _canvas := $Canvas as CanvasLayer

func _enter_tree() -> void:
	_bind_actor.call_deferred()

func _bind_actor() -> void:
	_bindings.clear()
	if not is_inside_tree():
		return
	if actor == null:
		actor = get_parent() as Node2D
	if not is_instance_valid(actor) or actor.is_queued_for_deletion():
		return
	if actor.has_signal("message_requested"):
		_bindings.bind(Signal(actor, "message_requested"), show)
	var status := actor.get_node_or_null(^"Status") as PlayerStatus
	var inventory := actor.get_node_or_null(^"Inventory") as PlayerInventory
	if status != null:
		_bindings.bind(status.consumption_finished, _on_consumption_finished)
	if inventory != null and inventory.item_actions != null:
		_bindings.bind(inventory.item_actions.craft_finished, _on_craft_finished)

func show(message: String, tone: StringName = &"neutral") -> void:
	if not is_inside_tree() or not is_node_ready() or message.is_empty() or not is_instance_valid(actor) \
			or actor.is_queued_for_deletion() or not actor.is_inside_tree():
		return
	if not TONES.has(tone):
		tone = &"neutral"
	for entry in _messages.duplicate():
		if entry.central:
			entry.hold_remaining = 0.0
			entry.speed = OLD_CENTRAL_SPEED
			_restart_tween(entry)
	var world_wrappers: Array[Node2D] = []
	for entry in _messages:
		if not entry.central:
			world_wrappers.append(entry.wrapper)
	while world_wrappers.size() >= MAX_LINES:
		_remove_message(world_wrappers.pop_front())
	_add_message(message, tone, false)
	if _inventory_open:
		_add_message(message, tone, true)
	_update_positions()
	message_shown.emit(message, tone)

func _add_message(message: String, tone: StringName, central: bool) -> void:
	var wrapper := Node2D.new()
	_canvas.add_child(wrapper)
	var drift := Node2D.new()
	wrapper.add_child(drift)
	var label := Label.new()
	label.text = message
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.label_settings = TEXT_STYLE.duplicate() as LabelSettings
	label.label_settings.font_color = TONES[tone]
	label.label_settings.outline_color = Color.BLACK
	label.label_settings.outline_size = 2
	if central:
		label.label_settings.font_size *= 2
	drift.add_child(label)
	label.size = label.get_minimum_size()
	label.position = Vector2(-label.size.x / 2.0, -label.size.y)
	label.modulate.a = 0.0
	var entry := {"wrapper": wrapper, "drift": drift, "central": central, "label": label,
		"fade_in_remaining": FADE_IN_SECONDS, "hold_remaining": CENTRAL_HOLD_SECONDS if central else WORLD_HOLD_SECONDS,
		"fade_remaining": FADE_SECONDS, "speed": CENTRAL_SPEED if central else 0.0, "tween_elapsed": 0.0}
	_messages.append(entry)
	_restart_tween(entry)

func _restart_tween(entry: Dictionary) -> void:
	if entry.has("tween"):
		entry.tween.kill()
	var duration: float = entry.fade_in_remaining + entry.hold_remaining + entry.fade_remaining
	entry.tween_elapsed = 0.0
	var tween: Tween = entry.wrapper.create_tween()
	entry.tween = tween
	tween.tween_method(_advance_message.bind(entry.wrapper), 0.0, duration, duration)
	tween.finished.connect(_remove_message.bind(entry.wrapper))

func _advance_message(elapsed: float, wrapper: Node2D) -> void:
	for entry in _messages:
		if entry.wrapper != wrapper:
			continue
		var delta := maxf(0.0, elapsed - float(entry.tween_elapsed))
		entry.tween_elapsed = elapsed
		entry.drift.position.y -= entry.speed * delta
		var fade_in_step := minf(delta, entry.fade_in_remaining)
		entry.fade_in_remaining = maxf(0.0, entry.fade_in_remaining - fade_in_step)
		delta -= fade_in_step
		var hold_step := minf(delta, entry.hold_remaining)
		entry.hold_remaining = maxf(0.0, entry.hold_remaining - hold_step)
		delta -= hold_step
		entry.fade_remaining = maxf(0.0, entry.fade_remaining - delta)
		entry.label.modulate.a = 1.0 - entry.fade_in_remaining / FADE_IN_SECONDS if entry.fade_in_remaining > 0.0 \
			else entry.fade_remaining / FADE_SECONDS
		return

func set_inventory_open(value: bool) -> void:
	_inventory_open = value

func _process(_delta: float) -> void:
	if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion():
		clear()
		return
	_update_positions()

func _update_positions() -> void:
	var world_count := 0
	for entry in _messages:
		if not entry.central:
			world_count += 1
	var world_index := 0
	for entry in _messages:
		var canvas_transform := actor.get_global_transform_with_canvas()
		var text_scale: Vector2 = Vector2.ONE if entry.central else canvas_transform.get_scale().abs()
		var anchor: Vector2 = get_viewport().get_visible_rect().get_center() if entry.central \
			else canvas_transform * Vector2(0.0, -HEAD_OFFSET)
		entry.wrapper.scale = text_scale
		entry.wrapper.position = anchor
		if not entry.central:
			entry.wrapper.position.y -= LINE_SPACING * text_scale.y * (world_count - world_index - 1)
			world_index += 1

func _remove_message(wrapper: Node2D) -> void:
	for index in range(_messages.size()):
		if _messages[index].wrapper == wrapper:
			_messages[index].tween.kill()
			_messages.remove_at(index)
			break
	if is_instance_valid(wrapper):
		wrapper.queue_free()

func clear() -> void:
	while not _messages.is_empty():
		_remove_message(_messages.front().wrapper)

func _exit_tree() -> void:
	_bindings.clear()
	clear()

func _on_consumption_finished(project_item_id: int, _result: ItemUseResult) -> void:
	if CONSUMPTION_MESSAGES.has(project_item_id):
		show(tr(CONSUMPTION_MESSAGES[project_item_id]), &"info")
		return
	var resource := ItemCreator.get_resource(project_item_id) as NumberItemResource
	if resource == null or resource.consumable == null:
		return
	var effect := resource.consumable
	var sentence := tr("I've used %s.")
	if effect.hunger > 0.0:
		sentence = tr("I've eaten %s.")
	elif effect.drink > 0.0 or effect.fills_thirst:
		sentence = tr("I've drunk %s.")
	show(sentence % tr(resource.item_name), &"info")

func _on_craft_finished(recipe: Recipe, succeeded: bool) -> void:
	if succeeded and recipe != null and recipe.result != null:
		show(tr("Crafted %s.") % tr(recipe.result.item_name), &"success")
	else:
		show(tr("I can't craft that right now."), &"failure")
