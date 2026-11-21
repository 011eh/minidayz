extends Node2D

func _ready() -> void:
	$CanvasLayer/InventoryUI.setup($Player)
	$CanvasLayer/StatusUI.setup($Player.status)
	var rows := {
		^"NumberItem": &"number", ^"Craft": &"tool", ^"Gear": &"gear",
		^"Knife": &"knife", ^"MeleeWeapon": &"melee", ^"Pistol": &"pistol",
		^"MainWeapon": &"main",
	}
	for row_name in rows:
		var marker := get_node(row_name) as Marker2D
		for item in DevItems.create_all(rows[row_name]):
			if item != null:
				marker.position.x += 25
				ItemTestWorld.set_position(item, marker.position)
				ItemTestWorld.add(self, item)
	$Player.status.hunger = 40
	$Player.status.thirst = 40
	_setup_status_areas()

func _draw() -> void:
	var colors := [Color.html('4ef4441d'), Color.html('64d8645e'), Color.html('da484927'),
		Color.html('426a2e'), Color.html('acbfc46a')]
	for index in range(colors.size()):
		var area := get_node("Area%d" % (index + 1)) as Area2D
		draw_circle(area.position, area.get_node("CollisionShape2D").shape.radius, colors[index])

func _setup_status_areas() -> void:
	$Area1.body_entered.connect(func(body: Node2D) -> void:
		$Player.status.hunger = 90
		$Player.status.thirst = 90
	)
	$Area1.body_exited.connect(_stop_vitamins)
	$Area2.body_entered.connect(func(body: Node2D) -> void:
		$Player.status.hunger = 90
		$Player.status.thirst = 90
		$Player.status.start_vitamins(9999)
	)
	$Area2.body_exited.connect(_stop_vitamins)
	$Area3.body_entered.connect(func(body: Node2D) -> void:
		$Player.status.is_bleeding = true
		$Player.status.bleed_rate = 20
	)
	$Area3.body_exited.connect(func(body: Node2D) -> void:
		$Player.status.is_bleeding = false
	)
	$Area4.body_entered.connect(func(body: Node2D) -> void:
		$Player.status.is_sick = true
	)
	$Area4.body_exited.connect(func(body: Node2D) -> void:
		$Player.status.is_sick = false
	)
	var hunger_rate: float = $Player.status.hunger_decrease_rate
	var thirst_rate: float = $Player.status.thirst_decrease_rate
	$Area5.body_entered.connect(func(body: Node2D) -> void:
		$Player.status.thirst_decrease_rate = 10
		$Player.status.hunger_decrease_rate = 10
	)
	$Area5.body_exited.connect(func(body: Node2D) -> void:
		$Player.status.hunger_decrease_rate = hunger_rate
		$Player.status.thirst_decrease_rate = thirst_rate
	)

func _stop_vitamins(body: Node2D) -> void:
	$Player.status.start_vitamins(0.001)

func stack_test() -> void:
	var examples := [
		[ItemTestIds.PROJECT_545_AMMO, 60], [ItemTestIds.PROJECT_545_AMMO, 1], [ItemTestIds.PROJECT_545_AMMO, 30],
		[ItemTestIds.PROJECT_BATTERY, 1], [ItemTestIds.PROJECT_ARMY_KNIFE, 1],
		[ItemTestIds.PROJECT_CLOAK_BROWN, 1], [ItemTestIds.PROJECT_DOWN_JACKET, 1],
	]
	for index in range(examples.size()):
		var item := ItemCreator.create_item_from_id(examples[index][0])
		if item == null:
			continue
		if item is NumberItem:
			item.number = examples[index][1]
		ItemTestWorld.set_position(item, Vector2(index * 25, 20))
		ItemTestWorld.add(self, item)
