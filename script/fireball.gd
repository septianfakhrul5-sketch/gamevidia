class_name Fireball
extends Area2D

# Bola api untuk skill magic. Dibuat sepenuhnya lewat kode (bentuk, tabrakan, efek api),
# jadi TIDAK perlu scene atau gambar. Kalau nanti punya sprite sendiri, buat scene
# fireball sendiri dan isi "Fireball Scene" di Inspector Player.

@export var speed: float = 500.0
@export var damage: int = 20
@export var lifetime: float = 2.0

# Diisi oleh player: 1 = kanan, -1 = kiri
var direction: int = 1:
	set(value):
		direction = value
		_update_trail()

var _time := 0.0
var _exploding := false
var _trail: CPUParticles2D


func _ready() -> void:
	# Tidak berada di layer mana pun, tapi mendeteksi semua layer
	collision_layer = 0
	collision_mask = 0xFFFFFFFF
	z_index = 5

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	shape.shape = circle
	add_child(shape)

	_trail = CPUParticles2D.new()
	_trail.amount = 20
	_trail.lifetime = 0.35
	_trail.local_coords = false
	_trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = 4.0
	_trail.spread = 25.0
	_trail.gravity = Vector2.ZERO
	_trail.initial_velocity_min = 20.0
	_trail.initial_velocity_max = 70.0
	_trail.scale_amount_min = 3.0
	_trail.scale_amount_max = 6.0

	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 0.6, 0.1, 0.9), Color(0.9, 0.1, 0.0, 0.0)])
	_trail.color_ramp = fade
	add_child(_trail)

	_update_trail()
	body_entered.connect(_on_body_entered)


func _update_trail() -> void:
	if _trail != null:
		_trail.direction = Vector2(-direction, 0)


func _physics_process(delta: float) -> void:
	if _exploding:
		return

	position.x += direction * speed * delta

	_time += delta
	queue_redraw()

	if _time >= lifetime:
		queue_free()


func _draw() -> void:
	# Api sederhana: tiga lingkaran bertumpuk, berkedip pelan
	var flicker := 1.0 + sin(_time * 30.0) * 0.12
	draw_circle(Vector2.ZERO, 16.0 * flicker, Color(1.0, 0.35, 0.05, 0.35))
	draw_circle(Vector2.ZERO, 11.0 * flicker, Color(1.0, 0.6, 0.1))
	draw_circle(Vector2.ZERO, 6.0 * flicker, Color(1.0, 0.95, 0.6))


func _on_body_entered(body: Node2D) -> void:
	if _exploding or body.is_in_group("player"):
		return

	if body.has_method("take_damage"):
		body.take_damage(damage)

	_explode()


func _explode() -> void:
	_exploding = true
	set_deferred("monitoring", false)
	_trail.emitting = false

	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(2.2, 2.2), 0.15)
	tween.parallel().tween_property(self, "modulate:a", 0.0, 0.15)
	tween.tween_callback(queue_free)
