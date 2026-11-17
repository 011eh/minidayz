class_name CreatureCorpse
extends Node2D

## Body left by a dead creature: plays die1 or die2 once (randomly mirrored) and stays on the last
## frame. The spawner removes corpses that are far from the player.

@onready var sprite: AnimatedSprite2D = $Sprite

var _frames: SpriteFrames
var _animation := &"die1"
var _mirrored := false

func setup(frames: SpriteFrames, rng: RandomNumberGenerator) -> void:
	_frames = frames
	var names := frames.get_animation_names()
	_animation = StringName(names[rng.randi_range(0, names.size() - 1)]) if not names.is_empty() else &""
	_mirrored = rng.randi_range(1, 2) == 1

func _ready() -> void:
	add_to_group(&"creature_corpse")
	z_index = -1
	if _frames == null or _animation.is_empty():
		return
	sprite.sprite_frames = _frames
	sprite.flip_h = _mirrored
	_frames.set_animation_loop(_animation, false)
	sprite.play(_animation)
