class_name PlayerDeployController
extends DeployController

func _actor_live(actor: Node2D) -> bool:
	return super._actor_live(actor) and VehicleActionPolicy.allows(actor)
