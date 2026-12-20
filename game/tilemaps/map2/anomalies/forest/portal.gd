extends Area2D

enum PortalType {LEFT, RIGHT}

@export var portal_type: PortalType = PortalType.LEFT

var processing_choice := false

func _on_body_entered(body: Node2D) -> void:
	if processing_choice or not body.is_in_group("player"):
		return
	
	processing_choice = true
	set_deferred("monitoring", false)
	ForestManager.validate_choice(portal_type as ForestManager.EntrySide)
	
	await get_tree().create_timer(5.0).timeout
	processing_choice = false
	monitoring = true
