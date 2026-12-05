extends CanvasLayer

# Urutan: index 0 = death, 1 = onelife, 2 = halflife, 3 = almosthalflife, 4 = fulllife
@export var states: Array[Texture2D]

@onready var bar: TextureRect = $HealthBar


func setup(current: int, _maximum: int) -> void:
	update_hearts(current)


func update_hearts(current: int) -> void:
	if states.is_empty():
		return
	current = clampi(current, 0, states.size() - 1)
	bar.texture = states[current]
