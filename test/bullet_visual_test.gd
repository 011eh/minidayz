extends Node2D

const PROJECTILE := preload("res://test/bullet_visual_projectile.gd")
const BOARD_SIZE := Vector2(1280.0, 672.0)
const MAX_DISTANCE := 360.0
const FIRE_INTERVAL := 0.1
const COLLISION_LAYER := 1 << 30
const MUZZLE_X := 398.0
const TARGET_DISTANCE := 230.0
const LANE_TOP := 183.0
const LANE_HEIGHT := 77.0
const TARGET_AMPLITUDE := 25.0
const TARGET_PERIOD := 1.8
const TARGET_SIZE := Vector2(12.0, 22.0)
const WALL_COLLISION_MARGIN := 0.01
const HIT_SECONDS := 0.9
const CURRENT_TRACER_COLOR := Color(1.0, 0.92, 0.6, 0.8)
const CURRENT_TRACER_SECONDS := 0.05
const GRADIENT_TRACER_SECONDS := 0.12
const PISTOL_FRAMES := [
	{"texture": preload("res://asset/images/effect/bullet_flight/pistol_flash.png"), "region": Rect2(0, 0, 12, 10), "baseline": 6.0},
	{"texture": preload("res://asset/images/effect/bullet_flight/pistol_flight.png"), "region": Rect2(0, 0, 12, 3), "baseline": 2.0},
]
const PELLET_FRAMES := [
	{"texture": preload("res://asset/images/effect/bullet_flight/shotgun_pellet_flash.png"), "region": Rect2(0, 0, 12, 10), "baseline": 6.0},
	{"texture": preload("res://asset/images/effect/bullet_flight/shotgun_pellet_flight.png"), "region": Rect2(0, 0, 12, 3), "baseline": 2.0},
]
const RIFLE_FRAMES := [
	{"texture": preload("res://asset/images/effect/bullet_flight/rifle_sheet.png"), "region": Rect2(1, 1, 15, 10), "baseline": 6.0},
	{"texture": preload("res://asset/images/effect/bullet_flight/rifle_sheet.png"), "region": Rect2(1, 13, 15, 3), "baseline": 2.0},
]
const MOSIN_FRAMES := [
	{"texture": preload("res://asset/images/effect/bullet_flight/mosin_sheet.png"), "region": Rect2(1, 1, 22, 10), "baseline": 6.0},
	{"texture": preload("res://asset/images/effect/bullet_flight/mosin_sheet.png"), "region": Rect2(1, 13, 22, 3), "baseline": 2.0},
]
const PRESETS := [
	{"name": "Pistol / FNX", "speed": 600.0, "pellets": 1, "spread": 0.0, "frames": PISTOL_FRAMES},
	{"name": "Colt 1911", "speed": 700.0, "pellets": 1, "spread": 0.0, "frames": PISTOL_FRAMES},
	{"name": "Shotgun", "speed": 700.0, "pellets": 5, "spread": 5.0, "frames": PELLET_FRAMES},
	{"name": "Rifle / M4", "speed": 800.0, "pellets": 1, "spread": 0.0, "frames": RIFLE_FRAMES},
	{"name": "Mosin", "speed": 1000.0, "pellets": 1, "spread": 0.0, "frames": MOSIN_FRAMES},
]
const LANE_NAMES := [
	"A. Current flat tracer", "B. Gradient tracer", "C. Moving sprite",
	"D. Additive glow + streak", "E. Particle trail", "F. Shader motion smear",
]
const LANE_DETAILS := [
	"Hitscan  /  1 px  /  0.05 s", "Hitscan  /  tapered width  /  0.12 s fade",
	"Flying bullet  /  swept collision", "Flying bullet  /  additive sprite + 30 px tail",
	"Flying bullet  /  CPU particles", "Flying bullet  /  smear follows velocity",
]

var _selected_preset := 0
var _elapsed := 0.0
var _cooldown := 0.0
var _fire_requested := false
var _fire_held := false
var _saved_time_scale := 1.0
var _lanes: Array[Dictionary] = []
var _tracers: Array[Dictionary] = []
var _hits: Array[Dictionary] = []
var _status: Label
var _projectiles: Node2D


func _ready() -> void:
	_saved_time_scale = Engine.time_scale
	_projectiles = Node2D.new()
	_projectiles.name = "FlyingBullets"
	add_child(_projectiles)
	_create_labels()
	for index in LANE_NAMES.size():
		_create_lane(index)
	_refresh_status()


func _exit_tree() -> void:
	Engine.time_scale = _saved_time_scale


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	var key := event as InputEventKey
	var code := key.physical_keycode if key.physical_keycode != 0 else key.keycode
	if code == KEY_SPACE:
		_fire_held = key.pressed
		if key.pressed:
			_fire_requested = true
		return
	if not key.pressed:
		return
	match code:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			_selected_preset = code - KEY_1
		KEY_T:
			Engine.time_scale = 0.25 if Engine.time_scale > 0.5 else 1.0
		KEY_MINUS, KEY_KP_SUBTRACT:
			Engine.time_scale = 0.25
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			Engine.time_scale = 1.0
	_refresh_status()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	var target_offset := sin(_elapsed * TAU / TARGET_PERIOD) * TARGET_AMPLITUDE
	for index in _lanes.size():
		var lane: Dictionary = _lanes[index]
		var target: StaticBody2D = lane.target
		target.position.y = _lane_center(index) + target_offset
		target.force_update_transform()
		lane.flash = maxf(0.0, lane.flash - delta)
	_update_effects(delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	if _fire_requested or (_fire_held and _cooldown <= 0.0001):
		_fire_all_lanes()
		_fire_requested = false
		_cooldown = FIRE_INTERVAL
	queue_redraw()


func _process(_delta: float) -> void:
	var viewport_size := get_viewport_rect().size
	var factor := minf(1.0, minf(viewport_size.x / BOARD_SIZE.x, viewport_size.y / BOARD_SIZE.y))
	scale = Vector2.ONE * factor
	position = (viewport_size - BOARD_SIZE * factor) * 0.5


func _create_labels() -> void:
	_label("Bullet flight comparison", Vector2(28, 14), 28, Color(0.95, 0.96, 1.0))
	_label("SPACE  Fire all lanes / hold for 0.10 s auto-fire     1-5  Select gun     T  Toggle slow motion     -  0.25x     +  1x", Vector2(28, 55), 17)
	_label("1  Pistol 600     2  Colt 700     3  Shotgun 700 / 5 pellets     4  Rifle 800     5  Mosin 1000  (px/s)", Vector2(28, 82), 16)
	_status = _label("", Vector2(28, 112), 19, Color(1.0, 0.84, 0.4))
	_label("Cyan target crosses every lane in sync. Red + marks a target hit, gold + marks a wall hit. Markers stay at impact.", Vector2(28, 143), 15)
	_label("MUZZLE", Vector2(MUZZLE_X - 26, 165), 11)
	_label("230 px", Vector2(MUZZLE_X + TARGET_DISTANCE - 20, 165), 11)
	_label("WALL / 360 px", Vector2(MUZZLE_X + MAX_DISTANCE - 26, 165), 11)
	_label("LAST IMPACT / SIMULATION TIME", Vector2(850, 165), 11)


func _create_lane(index: int) -> void:
	var row_top := LANE_TOP + index * LANE_HEIGHT
	_label(LANE_NAMES[index], Vector2(40, row_top + 10), 20, Color(0.94, 0.95, 1.0))
	_label(LANE_DETAILS[index], Vector2(40, row_top + 41), 14)
	var target := _body("MovingTarget", Vector2(MUZZLE_X + TARGET_DISTANCE, _lane_center(index)), TARGET_SIZE)
	# Rays ending exactly on a surface can miss it at the range boundary.
	var wall := _body("Wall", Vector2(MUZZLE_X + MAX_DISTANCE + 4.0 - WALL_COLLISION_MARGIN,
		_lane_center(index)), Vector2(8.0, 66.0))
	var result := _label("Ready", Vector2(850, row_top + 14), 18)
	_label("Instant hit" if index < 2 else "Flight ends on hit or at 360 px", Vector2(850, row_top + 42), 14)
	_lanes.append({"target": target, "wall": wall, "result": result, "flash": 0.0})


func _body(body_name: String, at: Vector2, body_size: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = body_name
	body.position = at
	body.collision_layer = COLLISION_LAYER
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = body_size
	shape.shape = rectangle
	body.add_child(shape)
	add_child(body)
	return body


func _label(text: String, at: Vector2, font_size: int, color := Color(0.63, 0.69, 0.79)) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	add_child(label)
	return label


func _refresh_status() -> void:
	var preset: Dictionary = PRESETS[_selected_preset]
	_status.text = "%s  |  %d px/s  |  360 px flight %.3f s  |  %.2fx time  |  Hitscan ignores speed" % [
		preset.name, preset.speed, MAX_DISTANCE / preset.speed, Engine.time_scale]


func _lane_center(index: int) -> float:
	return LANE_TOP + index * LANE_HEIGHT + LANE_HEIGHT * 0.5


func _fire_all_lanes() -> void:
	var preset: Dictionary = PRESETS[_selected_preset]
	for index in _lanes.size():
		_lanes[index].flash = CURRENT_TRACER_SECONDS
		for pellet in int(preset.pellets):
			var angle := 0.0
			if preset.pellets > 1:
				angle = deg_to_rad(lerpf(-preset.spread, preset.spread, float(pellet) / (preset.pellets - 1)))
			var direction := Vector2.RIGHT.rotated(angle)
			var muzzle := Vector2(MUZZLE_X, _lane_center(index))
			if index < 2:
				_fire_hitscan(index, muzzle, direction, index == 1 or pellet == int(preset.pellets) - 1)
			else:
				var bullet := PROJECTILE.new()
				bullet.position = muzzle
				bullet.configure(preset, index - 2, direction, COLLISION_LAYER)
				bullet.impacted.connect(_on_projectile_impact.bind(index))
				_projectiles.add_child(bullet)


func _fire_hitscan(index: int, muzzle: Vector2, direction: Vector2, show_tracer: bool) -> void:
	var end := muzzle + direction * MAX_DISTANCE
	var query := PhysicsRayQueryParameters2D.create(to_global(muzzle), to_global(end), COLLISION_LAYER)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		end = to_local(hit.position)
		_record_hit(index, end, hit.collider, 0.0)
	# The shared flat tracer is overwritten by each pellet during one shot.
	if not show_tracer:
		return
	var tracer := Line2D.new()
	tracer.points = PackedVector2Array([muzzle, end])
	tracer.width = 1.0
	tracer.default_color = CURRENT_TRACER_COLOR
	var seconds := CURRENT_TRACER_SECONDS
	if index == 1:
		seconds = GRADIENT_TRACER_SECONDS
		tracer.width = 2.5
		tracer.gradient = Gradient.new()
		tracer.gradient.colors = PackedColorArray([Color(1.0, 0.72, 0.25, 0.0), Color(1.0, 0.98, 0.8, 1.0)])
		tracer.width_curve = Curve.new()
		tracer.width_curve.add_point(Vector2(0.0, 0.0))
		tracer.width_curve.add_point(Vector2(0.85, 0.5))
		tracer.width_curve.add_point(Vector2(1.0, 1.0))
	add_child(tracer)
	_tracers.append({"line": tracer, "remaining": seconds, "seconds": seconds, "fade": index == 1})


func _on_projectile_impact(at: Vector2, collider: Object, flight_seconds: float, index: int) -> void:
	_record_hit(index, to_local(at), collider, flight_seconds)


func _record_hit(index: int, at: Vector2, collider: Object, flight_seconds: float) -> void:
	var target_hit: bool = collider == _lanes[index].target
	var color := Color(1.0, 0.35, 0.35) if target_hit else Color(1.0, 0.82, 0.35)
	_hits.append({"position": at, "remaining": HIT_SECONDS, "color": color})
	var result: Label = _lanes[index].result
	result.text = "%s  /  %.3f s" % ["TARGET" if target_hit else "WALL", flight_seconds]
	result.add_theme_color_override(&"font_color", color)


func _update_effects(delta: float) -> void:
	for index in range(_tracers.size() - 1, -1, -1):
		var effect: Dictionary = _tracers[index]
		effect.remaining -= delta
		var line: Line2D = effect.line
		if effect.remaining <= 0.0:
			line.queue_free()
			_tracers.remove_at(index)
		elif effect.fade:
			line.modulate.a = effect.remaining / effect.seconds
	for index in range(_hits.size() - 1, -1, -1):
		_hits[index].remaining -= delta
		if _hits[index].remaining <= 0.0:
			_hits.remove_at(index)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, BOARD_SIZE), Color(0.035, 0.045, 0.065))
	for index in _lanes.size():
		var y := _lane_center(index)
		draw_rect(Rect2(24, LANE_TOP + index * LANE_HEIGHT + 2, 1232, LANE_HEIGHT - 4), Color(0.065, 0.08, 0.11))
		draw_line(Vector2(MUZZLE_X, y), Vector2(MUZZLE_X + MAX_DISTANCE, y), Color(0.18, 0.21, 0.27), 1.0)
		for distance in [120.0, 240.0]:
			draw_line(Vector2(MUZZLE_X + distance, y - 3), Vector2(MUZZLE_X + distance, y + 3), Color(0.26, 0.29, 0.34), 1.0)
		draw_line(Vector2(MUZZLE_X + TARGET_DISTANCE, y - 34), Vector2(MUZZLE_X + TARGET_DISTANCE, y + 34), Color(0.12, 0.27, 0.3), 1.0)
		var target: StaticBody2D = _lanes[index].target
		draw_rect(Rect2(target.position - TARGET_SIZE * 0.5, TARGET_SIZE), Color(0.2, 0.8, 0.88))
		draw_circle(target.position, 3.0, Color(0.05, 0.22, 0.27))
		draw_rect(Rect2(MUZZLE_X + MAX_DISTANCE, y - 33, 8, 66), Color(0.43, 0.48, 0.58))
		draw_rect(Rect2(MUZZLE_X - 24, y - 5, 24, 10), Color(0.42, 0.49, 0.59))
		if _lanes[index].flash > 0.0:
			draw_circle(Vector2(MUZZLE_X + 2, y), 4.0, Color(1.0, 0.86, 0.4))
	for hit in _hits:
		var at: Vector2 = hit.position
		var color: Color = hit.color
		color.a = minf(1.0, hit.remaining / 0.2)
		draw_line(at - Vector2(5, 0), at + Vector2(5, 0), color, 1.0)
		draw_line(at - Vector2(0, 5), at + Vector2(0, 5), color, 1.0)
