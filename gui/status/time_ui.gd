class_name TimeUI
extends Control

signal hint_segment_shown(segment: int)

const ENTRY_DELAY := 2.0
const CHARACTER_SECONDS := 0.3
const HOLD_SECONDS := 1.0
const FADE_SECONDS := 2.0
const SEGMENT_COUNT := 4
const DAY_HINT_SECONDS := CHARACTER_SECONDS * SEGMENT_COUNT + HOLD_SECONDS + FADE_SECONDS
const DISPLAY_SCENE := preload("res://gui/status/time_ui.tscn")
var clock: GameClock
var time_label: Label
var day_label: Label
var click_audio: AudioStreamPlayer
var _bindings := SignalBindings.new()
var _entry_remaining := INF
var _hint_elapsed := INF
var _segments: PackedStringArray = []
var _shown_segments := 0
var _hint_day := 1

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_time(0)
		if is_finite(_hint_elapsed):
			_segments = tr("D|ay| |{day}").format({"day": _hint_day}).split("|")
			_shown_segments = mini(int(floor((_hint_elapsed + 0.0000001) / CHARACTER_SECONDS)), _segments.size())
			day_label.text = "".join(_segments.slice(0, _shown_segments))

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var display := DISPLAY_SCENE.instantiate()
	add_child(display)
	time_label = display.get_node("Layout/SafeArea/Bounds/Content/Clock/TimeLabel")
	day_label = display.get_node("Layout/SafeArea/Bounds/Content/DayLabel")
	click_audio = display.get_node("DayHintAudio")
	click_audio.stream = AudioStreams.one_shot(click_audio.stream)

func setup(value: GameClock) -> void:
	_bindings.clear()
	clock = value if is_instance_valid(value) and not value.is_queued_for_deletion() else null
	if is_instance_valid(clock):
		_bindings.bind(clock.minute_changed, _refresh_time)
		_bindings.bind(clock.dawn_reached, _show_day)
		_bindings.bind(clock.advanced, _advance)
		_bindings.bind(clock.run_reset, _reset)
	_reset()

func schedule_entry_hint() -> void:
	_entry_remaining = ENTRY_DELAY if is_instance_valid(clock) else INF

func _exit_tree() -> void:
	setup(null)

func _reset() -> void:
	_entry_remaining = INF
	_hint_elapsed = INF
	day_label.visible = false
	day_label.text = ""
	day_label.modulate.a = 1.0
	click_audio.stop()
	visible = is_instance_valid(clock)
	_refresh_time(0)

func _refresh_time(_minute: int) -> void:
	if is_instance_valid(clock):
		time_label.text = tr("%02d:%02d") % [clock.hour(), clock.minute()]

func _show_day(day: int) -> void:
	_entry_remaining = INF
	_hint_day = day
	_segments = tr("D|ay| |{day}").format({"day": day}).split("|")
	_shown_segments = 0
	_hint_elapsed = 0.0
	day_label.text = ""
	day_label.modulate.a = 1.0
	day_label.visible = true

func _advance(seconds: float) -> void:
	if not can_process() or seconds <= 0.0 or not is_finite(seconds):
		return
	var hint_seconds := seconds
	if is_finite(_entry_remaining):
		if seconds < _entry_remaining:
			_entry_remaining -= seconds
			return
		hint_seconds -= _entry_remaining
		_show_day(clock.day_count)
	if not is_finite(_hint_elapsed):
		return
	_hint_elapsed += hint_seconds
	while _shown_segments < _segments.size() and _hint_elapsed + 0.0000001 >= CHARACTER_SECONDS * (_shown_segments + 1):
		day_label.text += _segments[_shown_segments]
		_shown_segments += 1
		click_audio.play()
		hint_segment_shown.emit(_shown_segments)
	var fade_start := CHARACTER_SECONDS * _segments.size() + HOLD_SECONDS
	day_label.modulate.a = clampf(1.0 - (_hint_elapsed - fade_start) / FADE_SECONDS, 0.0, 1.0)
	if _hint_elapsed + 0.0000001 >= fade_start + FADE_SECONDS:
		day_label.visible = false
		_hint_elapsed = INF
