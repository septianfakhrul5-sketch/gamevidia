class_name Enemy
extends CharacterBody2D

const KNOCKBACK_FORCE = 250.0

@export var max_health = 10
@export var speed = 80.0
@export var chase_speed = 120.0
@export var contact_damage = 10
@export var sprite_frames: SpriteFrames
@export var patrol_distance = 200.0

var start_x = 0.0
var health = 0
var direction = 1
var is_hurt = false
var is_dead = false
var player: Node2D = null
var turn_cooldown = 0.0
@export var attack_range = 40.0
@export var attack_cooldown = 1.0
var is_attacking = false
var can_attack = true

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var detection_area: Area2D = $DetectionArea
@onready var hitbox: Area2D = $HitBox
@onready var wall_check: RayCast2D = $WallCheck
@onready var floor_check: RayCast2D = $FloorCheck


func _ready() -> void:
	start_x = global_position.x
	
	if sprite_frames:
		sprite.sprite_frames = sprite_frames
	health = max_health
	detection_area.body_entered.connect(_on_detection_entered)
	detection_area.body_exited.connect(_on_detection_exited)


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	if is_hurt:
		velocity.x = move_toward(velocity.x, 0, 600 * delta)
	elif is_attacking:
		velocity.x = 0
	elif player:
		var dx = player.global_position.x - global_position.x
		if abs(dx) > 10:
			direction = sign(dx)

		if abs(dx) <= attack_range and can_attack:
			start_attack()
		else:
			velocity.x = direction * chase_speed
	else:
		turn_cooldown -= delta
		if is_on_floor() and turn_cooldown <= 0.0:
			var too_far = abs(global_position.x - start_x) > patrol_distance
			if is_on_wall() or not floor_check.is_colliding() or too_far:
				turn_around()
		velocity.x = direction * speed

	update_facing()
	
	hitbox.position.x = abs(hitbox.position.x) * direction
	move_and_slide()

	if not is_hurt and not is_attacking:
		sprite.play("run" if velocity.x != 0 else "idle")


func update_facing() -> void:
	if direction == 0:
		return
	sprite.flip_h = direction < 0
	wall_check.target_position.x = abs(wall_check.target_position.x) * direction
	floor_check.position.x = abs(floor_check.position.x) * direction

func turn_around() -> void:
	direction *= -1
	turn_cooldown = 0.3
	update_facing()
	floor_check.force_raycast_update()
	wall_check.force_raycast_update()

func start_attack() -> void:
	is_attacking = true
	can_attack = false
	velocity.x = 0
	sprite.play("attack")

	# Damage diberikan di tengah animasi
	await get_tree().create_timer(0.3).timeout
	if is_dead:
		return
	if not is_hurt:
		for body in hitbox.get_overlapping_bodies():
			if body.is_in_group("player"):
				body.take_damage(contact_damage)

	await sprite.animation_finished
	if is_dead:
		return
	is_attacking = false

	await get_tree().create_timer(attack_cooldown).timeout
	can_attack = true

func take_damage(amount: int) -> void:
	if is_dead:
		return

	health -= amount

	if health <= 0:
		die()
		return

	is_hurt = true
	is_attacking = false                                    
	if sprite.sprite_frames.has_animation("hurt"):          
		sprite.play("hurt") 

	var knock_dir = -direction
	if player:
		knock_dir = sign(global_position.x - player.global_position.x)
	velocity.x = knock_dir * KNOCKBACK_FORCE
	velocity.y = -150

	sprite.modulate = Color.RED
	await get_tree().create_timer(0.3).timeout
	sprite.modulate = Color.WHITE
	is_hurt = false


func die() -> void:
	is_dead = true
	is_attacking = false
	velocity = Vector2.ZERO

	$CollisionShape2D.set_deferred("disabled", true)
	detection_area.set_deferred("monitoring", false)
	hitbox.set_deferred("monitoring", false)

	if sprite.sprite_frames.has_animation("death"):
		sprite.play("death")
		await sprite.animation_finished

	queue_free()


func _on_detection_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player = body


func _on_detection_exited(body: Node2D) -> void:
	if body == player:
		player = null
