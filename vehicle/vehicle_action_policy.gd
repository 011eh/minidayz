class_name VehicleActionPolicy
extends RefCounted

const OUTSIDE_ACTIONS := ["water_fill", "pump_drink", "fishing", "campfire_lighting",
	"planting", "deployment", "vehicle_refuel", "vehicle_repair"]

static func allows(actor: Node, feedback := false) -> bool:
	if not WorldActionContext.is_live(actor):
		return false
	if actor is Player and actor.is_driving():
		if feedback:
			actor.show_message(actor.tr("I can't do that inside a vehicle."), &"failure")
		return false
	return true

static func allows_saved_action(actor: Node, data: Dictionary) -> bool:
	if data.get("kind") in OUTSIDE_ACTIONS or (data.get("kind") == "raw_food" and data.get("intent") == "cook"):
		return allows(actor)
	return true
