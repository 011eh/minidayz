class_name FloatingLog
extends Node

signal message_shown(message: String, tone: StringName)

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
@onready var layout: InterfaceLayout = $Canvas/Layout

func _ready() -> void:
	layout.layout_changed.connect(_resize_messages)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		for entry in _messages:
			entry.label.text = entry.text.translated()
		_resize_messages()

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
		_bindings.bind(Signal(actor, "message_requested"), _show_actor_message)
	var status := actor.get_node_or_null(^"Status") as PlayerStatus
	var inventory := actor.get_node_or_null(^"Inventory") as PlayerInventory
	if status != null:
		_bindings.bind(status.consumption_finished, _on_consumption_finished)
	if inventory != null and inventory.item_actions != null:
		_bindings.bind(inventory.item_actions.craft_finished, _on_craft_finished)

func _show_actor_message(message: String, tone: StringName) -> void:
	if actor is Player and actor.message_text.source_text() == message:
		show(actor.message_text.source, tone, actor.message_text.arguments)
	else:
		show(message, tone)

func show(message: String, tone: StringName = &"neutral", values: Array = []) -> void:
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
	var text := InterfaceMessage.new(message, values)
	_add_message(text, tone, false)
	if _inventory_open:
		_add_message(text, tone, true)
	_update_positions()
	message_shown.emit(text.translated(), tone)

func _add_message(message: InterfaceMessage, tone: StringName, central: bool) -> void:
	var wrapper := Node2D.new()
	layout.content.add_child(wrapper)
	var drift := Node2D.new()
	wrapper.add_child(drift)
	var label := Label.new()
	label.text = message.translated()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = &"CentralFloatingText" if central else &"FloatingText"
	drift.add_child(label)
	label.label_settings = LabelSettings.new()
	label.label_settings.font = label.get_theme_font(&"font")
	label.label_settings.font_size = label.get_theme_font_size(&"font_size")
	label.label_settings.font_color = TONES[tone]
	label.label_settings.outline_color = label.get_theme_color(&"font_outline_color")
	label.label_settings.outline_size = label.get_theme_constant(&"outline_size")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resize_label(label)
	label.modulate.a = 0.0
	var entry := {"wrapper": wrapper, "drift": drift, "central": central, "label": label, "text": message,
		"fade_in_remaining": FADE_IN_SECONDS, "hold_remaining": CENTRAL_HOLD_SECONDS if central else WORLD_HOLD_SECONDS,
		"fade_remaining": FADE_SECONDS, "speed": CENTRAL_SPEED if central else 0.0, "travel": 0.0, "tween_elapsed": 0.0}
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
		entry.travel -= entry.speed * delta
		var fade_in_step := minf(delta, entry.fade_in_remaining)
		entry.fade_in_remaining = maxf(0.0, entry.fade_in_remaining - fade_in_step)
		delta -= fade_in_step
		var hold_step := minf(delta, entry.hold_remaining)
		entry.hold_remaining = maxf(0.0, entry.hold_remaining - hold_step)
		delta -= hold_step
		entry.fade_remaining = maxf(0.0, entry.fade_remaining - delta)
		entry.label.modulate.a = 1.0 - entry.fade_in_remaining / FADE_IN_SECONDS if entry.fade_in_remaining > 0.0 \
			else entry.fade_remaining / FADE_SECONDS
		_update_positions()
		return

func set_inventory_open(value: bool) -> void:
	_inventory_open = value

func _process(_delta: float) -> void:
	if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion():
		clear()
		return
	_update_positions()

func _update_positions() -> void:
	if not is_instance_valid(actor) or not actor.is_inside_tree():
		return
	var actor_position := actor.get_global_transform_with_canvas().origin
	var anchor := layout.content.get_global_transform_with_canvas().affine_inverse() * actor_position
	var head_entries: Array[Dictionary] = []
	var head_bounds := Rect2()
	var line_offset := 0.0
	for index in range(_messages.size() - 1, -1, -1):
		var entry := _messages[index]
		var label := entry.label as Label
		var border := float(label.label_settings.outline_size)
		var rect := Rect2(label.position, label.size).grow(border)
		if entry.central:
			var desired: Vector2 = layout.content.size / 2.0 + Vector2(0.0, entry.travel)
			entry.wrapper.position = (layout.content.size / 2.0).floor()
			entry.drift.position = _clamp_anchor(desired, rect).floor() - entry.wrapper.position
		else:
			entry.wrapper.position = (anchor - Vector2(0.0, HEAD_OFFSET + line_offset)).floor()
			rect.position += entry.wrapper.position
			head_bounds = rect if head_entries.is_empty() else head_bounds.merge(rect)
			head_entries.append(entry)
			line_offset += maxf(LINE_SPACING, label.size.y + border * 2.0)
	var head_shift := _clamp_anchor(Vector2.ZERO, head_bounds).ceil()
	for entry in head_entries:
		entry.wrapper.position += head_shift

func _clamp_anchor(anchor: Vector2, rect: Rect2) -> Vector2:
	var minimum := (Vector2.ONE - rect.position).ceil()
	var maximum := (layout.content.size - Vector2.ONE - rect.end).floor().max(minimum)
	return anchor.clamp(minimum, maximum)

func _resize_messages() -> void:
	for entry in _messages:
		_resize_label(entry.label)
	_update_positions()

func _resize_label(label: Label) -> void:
	var border := float(label.label_settings.outline_size)
	var natural_size := label.label_settings.font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, label.label_settings.font_size)
	var width := minf(ceilf(natural_size.x), maxf(1.0, floorf(layout.content.size.x - (border + 1.0) * 2.0)))
	label.custom_maximum_size = Vector2(width, -1.0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size = Vector2(width, 0.0)
	label.size.y = ceilf(label.get_minimum_size().y)
	label.position = Vector2(-label.size.x / 2.0, -label.size.y).floor()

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
		show(CONSUMPTION_MESSAGES[project_item_id], &"info")
		return
	var resource := ItemCreator.get_resource(project_item_id) as NumberItemResource
	if resource == null or resource.consumable == null:
		return
	var effect := resource.consumable
	var sentence := "I've used %s."
	if effect.hunger > 0.0:
		sentence = "I've eaten %s."
	elif effect.drink > 0.0 or effect.fills_thirst:
		sentence = "I've drunk %s."
	show(sentence, &"info", [resource.item_name])

func _on_craft_finished(recipe: Recipe, succeeded: bool) -> void:
	if succeeded and recipe != null and recipe.result != null:
		show("Crafted %s.", &"success", [recipe.result.item_name])
	else:
		show("I can't craft that right now.", &"failure")
