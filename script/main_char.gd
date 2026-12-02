extends CharacterBody2D

# ==================================
# HEALTH SETTINGS
# ==================================

const MAX_HEALTH = 100
var health = MAX_HEALTH
var invincible = false
var is_dead = false

# ==================================
# MOVEMENT SETTINGS
# ==================================

const SPEED = 300.0
const JUMP_VELOCITY = -400.0


# ==================================
# ATTACK SETTINGS
# ==================================

const ATTACK1_DAMAGE = 10
const ATTACK2_DAMAGE = 25

var is_attacking = false
var hit_targets: Array[Node2D] = []


# ==================================
# DASH SETTINGS
# ==================================

const DASH_SPEED = 900.0
const DASH_DURATION = 0.25
const DASH_COOLDOWN = 0.8

var is_dashing = false
var can_dash = true
var dash_direction = 1
var has_air_dashed = false
var is_casting = false

# ==================================
# NODE REFERENCES
# ==================================

@onready var player_ui: AnimatedSprite2D = $player_ui
@onready var attack_area: Area2D = $Attack_area


# ==================================
# READY
# ==================================

func _ready() -> void:

	add_to_group("player")

	attack_area.monitoring = false

	attack_area.body_entered.connect(_on_attack_area_body_entered)

	player_ui.animation_finished.connect(_on_animation_finished)


# ==================================
# PHYSICS PROCESS
# ==================================

func _physics_process(delta: float) -> void:

	# Gravity
	if is_on_floor():
		has_air_dashed = false
	elif not is_dashing:
		velocity += get_gravity() * delta

	# DASH INPUT
	if Input.is_action_just_pressed("dash"):
		start_dash()

	# ATTACK INPUT
	if not is_attacking and not is_dashing and not is_casting:

		if Input.is_action_just_pressed("attack1"):
			start_attack("attack1")

		elif Input.is_action_just_pressed("attack2"):
			start_attack("attack2")

	# MOVEMENT
	if is_dashing:

		velocity.x = dash_direction * DASH_SPEED

	elif is_attacking or is_casting:

		# Jika sedang menyerang di udara, tetap bisa bergerak
		if not is_on_floor():

			var direction := Input.get_axis("move_left", "move_right")

			if direction:
				player_ui.flip_h = direction < 0
				velocity.x = direction * SPEED
			else:
				velocity.x = move_toward(velocity.x, 0, SPEED)
		
		else:
			# Jika menyerang di tanah, tetap diam
			velocity.x = move_toward(velocity.x, 0, SPEED)

	else:

		# Jump
		if Input.is_action_just_pressed("ui_accept") and is_on_floor():
			velocity.y = JUMP_VELOCITY
		
		#Dash
		if is_dashing:
			
			velocity.x = dash_direction * DASH_SPEED
			velocity.y = 0
		
		# Movement A dan D
		var direction := Input.get_axis("move_left", "move_right")

		if direction:
			player_ui.flip_h = direction < 0
			velocity.x = direction * SPEED

		else:
			velocity.x = move_toward(velocity.x, 0, SPEED)
	move_and_slide()
	# ANIMATION
	if is_dashing or is_attacking or is_casting:
		return

	if not is_on_floor():
		player_ui.play("jump")

	elif velocity.x != 0:
		player_ui.play("run")

	else:
		player_ui.play("idle")


# ==================================
# DASH
# ==================================

func start_dash() -> void:

	if not can_dash or is_dashing or is_attacking or is_casting:
		return

	if not is_on_floor():
		if has_air_dashed:
			return
		has_air_dashed = true

	is_dashing = true
	can_dash = false
	velocity.y = 0
	
	dash_direction = -1 if player_ui.flip_h else 1

	hit_targets.clear()

	attack_area.position.x = abs(attack_area.position.x) * dash_direction

	player_ui.play("dash")

	attack_area.monitoring = true

	await get_tree().physics_frame

	for body in attack_area.get_overlapping_bodies():
		apply_damage(body)

	velocity.x = dash_direction * DASH_SPEED

	await get_tree().create_timer(DASH_DURATION).timeout

	is_dashing = false

	attack_area.monitoring = false

	await get_tree().create_timer(DASH_COOLDOWN).timeout

	can_dash = true


# ==================================
# NORMAL ATTACK
# ==================================

func start_attack(attack_name: String) -> void:

	is_attacking = true

	hit_targets.clear()

	var facing = -1 if player_ui.flip_h else 1

	attack_area.position.x = abs(attack_area.position.x) * facing

	player_ui.play(attack_name)

	attack_area.monitoring = true



# ==================================
# DAMAGE SYSTEM
# ==================================

func _on_attack_area_body_entered(body: Node2D) -> void:

	apply_damage(body)


func apply_damage(body: Node2D) -> void:

	if body in hit_targets:
		return

	if body.has_method("take_damage"):

		hit_targets.append(body)

		if is_dashing:
			body.take_damage(ATTACK1_DAMAGE)

		elif player_ui.animation == "attack1":
			body.take_damage(ATTACK1_DAMAGE)

		elif player_ui.animation == "attack2":
			body.take_damage(ATTACK2_DAMAGE)


# ==================================
# ANIMATION FINISHED
# ==================================

func _on_animation_finished() -> void:

	# Dash diatur oleh timer
	if is_dashing:
		return

	# Mengakhiri attack
	if is_attacking:

		if player_ui.animation == "attack1" or player_ui.animation == "attack2":

			is_attacking = false

			attack_area.monitoring = false

# ==================================
# HEALTH
# ==================================

func take_damage(amount: int) -> void:
	if invincible or is_dead:
		return

	health -= amount
	print("Player HP: ", health)

	if health <= 0:
		die()
		return

	invincible = true
	player_ui.modulate = Color(1, 1, 1, 0.5)
	await get_tree().create_timer(0.8).timeout
	player_ui.modulate = Color.WHITE
	invincible = false


func die() -> void:
	is_dead = true
	set_physics_process(false)
	player_ui.modulate = Color.DARK_RED
	await get_tree().create_timer(1.0).timeout
	get_tree().reload_current_scene()
