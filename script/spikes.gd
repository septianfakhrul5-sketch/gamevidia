extends Area2D

@export var damage: int = 1

func _physics_process(_delta: float) -> void:
	# Dicek tiap frame supaya player yang diam di atas duri tetap kena damage
	# setelah masa kebalnya habis.
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and body.has_method("take_damage"):
			body.take_damage(damage)
