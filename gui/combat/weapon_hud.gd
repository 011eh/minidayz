class_name WeaponHUD
extends Control

const CROSSHAIR_COLUMNS := 3
const CROSSHAIR_FRAME_SIZE := Vector2(128.0 / 3.0, 42.0)
const EMPTY_HINT_SECONDS := 2.0

var player: Player
var _aim_state: State
var crosshair_frame := -1
var _empty_weapon: RangedWeapon
var _empty_timer: Timer
var _crosshair_timer: Timer
var _connections: Array[Dictionary] = []
var _refresh_pending := false

@onready var ammo_label: Label = $Ammo
@onready var crosshair: TextureRect = $Crosshair

func _ready() -> void:
	crosshair.texture = crosshair.texture.duplicate()
	_empty_timer = Timer.new()
	_empty_timer.one_shot = true
	_empty_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	add_child(_empty_timer)
	_empty_timer.timeout.connect(_clear_empty_hint)
	_crosshair_timer = Timer.new()
	_crosshair_timer.wait_time = RangedFirer.DISPERSION_STEP
	_crosshair_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	add_child(_crosshair_timer)
	_crosshair_timer.timeout.connect(_refresh_crosshair)
	_crosshair_timer.start()
	setup(player)

func _enter_tree() -> void:
	if is_node_ready():
		_connect_sources()
		refresh()

func _exit_tree() -> void:
	_disconnect_sources()

func setup(value: Player) -> void:
	_disconnect_sources()
	player = value if is_instance_valid(value) and not value.is_queued_for_deletion() else null
	_aim_state = player.state_machine.get_node("Aim") if player != null else null
	_empty_weapon = null
	if _empty_timer == null:
		return
	_empty_timer.stop()
	_connect_sources()
	refresh()

func _connect_sources() -> void:
	if not is_instance_valid(player):
		return
	var firer := player.ranged_firer
	_connect(firer.fired, _on_fired)
	_connect(firer.empty_clicked, _on_empty_clicked)
	_connect(firer.reload_started, _on_reload_started)
	_connect(firer.reload_finished, _on_reload_finished)
	_connect(player.inventory.equipment_changed, _on_inventory_changed)
	_connect(player.inventory.slot_item_changed, _on_inventory_changed)
	for item in player.inventory.equipment_slots:
		_connect_item(item)
	# The 0.1 s weapon-switch cooldown timeout clears the empty hint.
	_connect(player.weapon_hands.switch_timer.timeout, _clear_empty_hint)
	_connect(player.weapon_hands.held_weapon_changed, _on_held_weapon_changed)
	_connect(player.control_permission_changed, refresh)
	_connect(player.died, refresh)

func _connect_item(item: Item) -> void:
	if item == null or item.changed.is_connected(_on_item_changed):
		return
	_connect(item.changed, _on_item_changed)
	if item is Gear:
		for stored in item.slots:
			_connect_item(stored)

func _connect(source: Signal, callback: Callable) -> void:
	if not source.is_connected(callback):
		source.connect(callback)
		_connections.append({"signal": source, "callback": callback})

func _disconnect_sources() -> void:
	for connection in _connections:
		var source: Signal = connection.signal
		if is_instance_valid(source.get_object()) and source.is_connected(connection.callback):
			source.disconnect(connection.callback)
	_connections.clear()

func _on_fired(_weapon: RangedWeapon, _pellets: int) -> void:
	_clear_empty_hint()

func _on_reload_started(_weapon: RangedWeapon, _seconds: float) -> void:
	_clear_empty_hint()

func _on_reload_finished(_weapon: RangedWeapon) -> void:
	refresh()

func _on_held_weapon_changed(_slot: PlayerInventory.EquipmentType) -> void:
	_clear_empty_hint()

func _on_inventory_changed(_type: int, _item: Item) -> void:
	_on_item_changed()

func _on_item_changed() -> void:
	if not _refresh_pending:
		_refresh_pending = true
		call_deferred("_refresh_inventory")

func _refresh_inventory() -> void:
	_refresh_pending = false
	if is_inside_tree():
		_disconnect_sources()
		_connect_sources()
		refresh()

func _on_empty_clicked(weapon: RangedWeapon) -> void:
	if weapon.durability > 0.0 and weapon.get_round_count() == 0:
		_empty_weapon = weapon
		_empty_timer.start(EMPTY_HINT_SECONDS)
	refresh()

func _clear_empty_hint() -> void:
	_empty_weapon = null
	_empty_timer.stop()
	refresh()

func _process(_delta: float) -> void:
	crosshair.visible = is_instance_valid(player) and is_instance_valid(_aim_state) and player.state_machine.current == _aim_state
	if crosshair.visible:
		crosshair.global_position = get_viewport().get_mouse_position() - crosshair.size / 2.0

func refresh() -> void:
	if ammo_label == null:
		return
	var firer: RangedFirer = player.ranged_firer if is_instance_valid(player) else null
	var weapon := firer.current_weapon() if firer != null else null
	ammo_label.visible = weapon != null
	if weapon != null:
		if firer.is_reloading():
			ammo_label.text = "RELOAD"
		elif weapon.durability <= 0.0:
			ammo_label.text = "BROKEN"
		elif is_instance_valid(_empty_weapon) and weapon == _empty_weapon and weapon.get_round_count() == 0:
			ammo_label.text = "EMPTY MAGAZINE"
		else:
			ammo_label.text = "%d / %d" % [weapon.get_round_count(), firer.reserve_count(weapon)]
	_refresh_crosshair()

func _refresh_crosshair() -> void:
	var firer: RangedFirer = player.ranged_firer if is_instance_valid(player) else null
	var weapon := firer.current_weapon() if firer != null else null
	if weapon == null:
		return
	var resource := weapon.get_resource()
	var frame := CombatRules.crosshair_frame(firer.dispersion, resource.basic_spread, resource.max_spread)
	if frame != crosshair_frame:
		crosshair_frame = frame
		var atlas := crosshair.texture as AtlasTexture
		atlas.region = Rect2(Vector2(frame % CROSSHAIR_COLUMNS, frame / CROSSHAIR_COLUMNS) * CROSSHAIR_FRAME_SIZE,
			CROSSHAIR_FRAME_SIZE)
