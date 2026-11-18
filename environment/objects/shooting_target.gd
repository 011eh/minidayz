class_name ShootingTarget
extends Node2D

const METAL_OBSTACLE_WEAR := 0.2
const OTHER_OBSTACLE_WEAR := 1.0
const METAL_PROJECT_WEAPONS := [154, 157, 153] # Project item ids: Fire axe, Pipe Wrench, Crowbar.

var raised := false

func _ready() -> void:
	# Resolve this projectile-only obstacle before the shared melee cast discards non-damageable bodies.
	process_physics_priority = -1
	$Sound.stream = AudioStreams.one_shot($Sound.stream)
	set_raised(raised)

func _physics_process(_delta: float) -> void:
	if not raised or not WorldActionContext.is_live(self):
		return
	for actor in get_tree().get_nodes_in_group(&"player"):
		if actor is Player and WorldActionContext.belongs_to(self, actor):
			resolve_melee(actor.melee_attacker)

func resolve_melee(melee: MeleeAttacker) -> bool:
	if not raised or not WorldActionContext.is_live(self) or not can_process() \
			or not WorldActionContext.is_live(melee) or not melee.can_process() or not melee.is_swinging() \
			or not WorldActionContext.belongs_to(self, melee.get_parent()):
		return false
	var cast := melee.hit_cast
	cast.force_shapecast_update()
	var target: StaticBody2D
	for index in cast.get_collision_count():
		var body := cast.get_collider(index) as CollisionObject2D
		if not WorldActionContext.is_live(body):
			continue
		# Keep enemy/vehicle selection and ordinary world obstacles in the shared resolver.
		if body.collision_layer & PhysicsLayers.WORLD or \
				(body.collision_layer & PhysicsLayers.ENEMY and body.has_method(&"take_damage")):
			return false
		if target == null and body.get_parent() is ShootingTarget:
			target = body
	if target != $TargetBody:
		return false
	var weapon := melee._weapon
	if Item.is_live(weapon):
		weapon.wear(METAL_OBSTACLE_WEAR if weapon.resource.id in METAL_PROJECT_WEAPONS else OTHER_OBSTACLE_WEAR)
	# The shared endpoint owns feedback and swing completion; suppress its uniform wear after material settlement.
	melee._weapon = null
	melee.strike_obstacle()
	return true

func set_raised(value: bool, play_sound := false) -> void:
	raised = value
	$Sprite.visible = not value
	$TargetBody/Sprite.visible = value
	$TargetBody/Shape.set_deferred(&"disabled", not value)
	if play_sound and is_inside_tree():
		$Sound.play()
