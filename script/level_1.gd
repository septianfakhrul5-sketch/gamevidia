extends Node2D

@onready var hud = $HUD
@onready var player = $Main_Characther/CharacterBody2D


func _ready() -> void:
	hud.setup(player.health, player.MAX_HEALTH)
	player.health_changed.connect(_on_player_health_changed)


func _on_player_health_changed(current: int, _maximum: int) -> void:
	hud.update_hearts(current)
