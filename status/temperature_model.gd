class_name TemperatureModel
extends RefCounted

static func clothing_heat(inventory: PlayerInventory) -> float:
	if not is_instance_valid(inventory):
		return 0.0
	var total := 0.0
	for slot in [PlayerInventory.EquipmentType.CLOTHES, PlayerInventory.EquipmentType.PANTS, PlayerInventory.EquipmentType.HELMET]:
		var gear := inventory.equipment_slots[slot] as Gear
		if Item.is_live(gear):
			total += gear.resource.heat * gear.durability / 100.0
	return total

static func query(inventory: PlayerInventory, clock: GameClock, weather: GameWeather, probe: HeatProbe, profile: DifficultyProfile, perks: Callable) -> float:
	if not is_instance_valid(clock) or not is_instance_valid(weather):
		return 0.0
	var total := clothing_heat(inventory) - profile.day_cold
	if clock.is_night():
		total -= profile.night_cold
	if weather.is_raining and not (is_instance_valid(probe) and probe.is_under_eave()):
		total -= profile.rain_cold
	if is_instance_valid(probe):
		for source in probe.heating_sources():
			var heat := source.heat_value
			if source.is_warm_zone and perks.is_valid() and perks.call(&"sweethome"):
				heat += heat / 2.0
			total += heat
	if perks.is_valid() and perks.call(&"snowborn"):
		total += 2.0
	return total
