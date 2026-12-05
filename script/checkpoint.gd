extends Area2D

# Taruh node ini sedikit DI ATAS tanah, karena posisinya dipakai sebagai titik respawn.
# Pastikan Collision Mask Area2D ini mencakup layer milik Player.

var activated = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if activated:
		return

	if body.is_in_group("player") and body.has_method("set_checkpoint"):
		activated = true
		body.set_checkpoint(global_position)
		modulate = Color(0.6, 1, 0.6)   # tanda visual sederhana: berubah hijau
