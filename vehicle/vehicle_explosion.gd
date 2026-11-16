class_name VehicleExplosion
extends Node2D

const FLASH_TEXTURE := preload("res://asset/images/car/car_explode.png")
const CORPSE_TEXTURE := preload("res://asset/images/car/car_body_corpse-sheet0.png")
const PIECE_TEXTURE := preload("res://asset/images/effect/eff_uaz_piece-sheet0.png")
const EXPLOSION_SOUND := preload("res://asset/media/car/car_explode.ogg")
const LIFETIME := 3.0
const FLASH_SECONDS := 0.5
const ANIMATION_FPS := 16.0
const ANIMATION_COLUMNS := 3
const ANIMATION_ROWS := 3
const PIECE_COUNT := 8
const PIECE_DRAG := 150.0

var flash := Sprite2D.new()
var corpse := Sprite2D.new()
var smoke := CPUParticles2D.new()
var light := PointLight2D.new()
var audio: AudioStreamPlayer2D
var _pieces: Array[Dictionary] = []
var _elapsed := 0.0

func _init() -> void:
	name = "VehicleExplosion"
	flash.texture = FLASH_TEXTURE
	flash.hframes = ANIMATION_COLUMNS
	flash.vframes = ANIMATION_ROWS
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	flash.material = unshaded
	corpse.texture = CORPSE_TEXTURE
	add_child(corpse)
	add_child(flash)
	smoke.texture = VehiclePresentation.smoke_texture()
	smoke.amount = 24
	smoke.lifetime = 2.0
	smoke.one_shot = true
	smoke.explosiveness = 1.0
	smoke.local_coords = false
	smoke.direction = Vector2.UP
	smoke.spread = 60.0
	smoke.gravity = Vector2.ZERO
	smoke.initial_velocity_min = 15.0
	smoke.initial_velocity_max = 40.0
	smoke.scale_amount_min = 3.0
	smoke.scale_amount_max = 6.0
	smoke.color_ramp = VehiclePresentation.smoke_gradient()
	add_child(smoke)
	light.texture = preload("res://asset/images/effect/light_sprite-sheet0.png")
	light.color = Color(1, 0.7, 0.2)
	add_child(light)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for index in range(PIECE_COUNT):
		var piece := Sprite2D.new()
		piece.texture = PIECE_TEXTURE
		piece.hframes = 2
		piece.vframes = 2
		piece.frame = index % 4
		add_child(piece)
		_pieces.append({"sprite": piece,
			"velocity": Vector2.UP.rotated(deg_to_rad(rng.randf_range(-70.0, 70.0))) * rng.randf_range(250.0, 400.0),
			"spin": rng.randf_range(-TAU, TAU)})

func _ready() -> void:
	smoke.restart()
	audio = VehiclePresentation.play_sound(get_parent(), global_position, EXPLOSION_SOUND)

func _process(seconds: float) -> void:
	advance(seconds)

func advance(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0 or not WorldActionContext.is_live(self):
		return
	_elapsed += seconds
	flash.frame = mini(int(_elapsed * ANIMATION_FPS), ANIMATION_COLUMNS * ANIMATION_ROWS - 1)
	flash.visible = _elapsed < ANIMATION_COLUMNS * ANIMATION_ROWS / ANIMATION_FPS
	light.energy = maxf(0.0, 1.0 - _elapsed / FLASH_SECONDS)
	light.enabled = _elapsed < FLASH_SECONDS
	corpse.modulate.a = clampf(LIFETIME - _elapsed, 0.0, 1.0)
	for entry in _pieces:
		var piece: Sprite2D = entry.sprite
		piece.position += entry.velocity * seconds
		piece.rotation += entry.spin * seconds
		piece.modulate.a = corpse.modulate.a
		entry.velocity = entry.velocity.move_toward(Vector2.ZERO, PIECE_DRAG * seconds)
	if _elapsed >= LIFETIME:
		queue_free()
