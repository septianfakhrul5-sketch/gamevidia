extends CharacterBody2D

signal health_changed(current: int, maximum: int)

# ==================================
# HEALTH SETTINGS
# ==================================

const MAX_HEALTH = 4
var health = MAX_HEALTH
var invincible = false
var is_dead = false

# Batas jatuh: kalau posisi Y player melewati angka ini, player mati.
# Atur di Inspector sedikit di bawah platform terendah di level kamu.
@export var fall_death_y: float = 2500.0

# Posisi respawn saat jatuh. Awalnya posisi start, lalu berubah tiap kena checkpoint.
var respawn_position: Vector2

# ==================================
# MOVEMENT SETTINGS
# ==================================

const SPEED = 300.0
const JUMP_VELOCITY = -450.0
const MAX_JUMPS = 2          # 2 = double jump, 3 = triple jump

var jump_count = 0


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


# ==================================
# MAGIC SETTINGS
# ==================================

var is_casting = false

@export var fireball_scene: PackedScene


# ==================================
# NODE REFERENCES
# ==================================

@onready var player_ui: AnimatedSprite2D = $player_ui
@onready var attack_area: Area2D = $Attack_area
@onready var fire_point: Marker2D = $FireballSpawn


# ==================================
# READY
# ==================================

func _ready() -> void:

	add_to_group("player")

	respawn_position = global_position

	attack_area.monitoring = false

	attack_area.body_entered.connect(_on_attack_area_body_entered)

	player_ui.animation_finished.connect(_on_animation_finished)


# ==================================
# PHYSICS PROCESS
# ==================================

func _physics_process(delta: float) -> void:

	# JATUH KE JURANG: kurangi 1 love lalu respawn di checkpoint
	if global_position.y > fall_death_y:
		fall_respawn()
		return

	# Gravity
	if is_on_floor():
		has_air_dashed = false
		jump_count = 0
	else:
		# Jatuh dari tepi tanpa lompat: hitung sebagai 1 lompatan terpakai
		if jump_count == 0:
			jump_count = 1

		if not is_dashing:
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

		# MAGIC INPUT
		elif Input.is_action_just_pressed("magic"):
			start_magic()

	# MOVEMENT
	if is_dashing:

		velocity.x = dash_direction * DASH_SPEED
		velocity.y = 0

	elif is_attacking or is_casting:

		# Menyerang di udara: tetap bisa bergerak
		if not is_on_floor():

			var air_dir := Input.get_axis("move_left", "move_right")

			if air_dir:
				velocity.x = air_dir * SPEED
			else:
				velocity.x = move_toward(velocity.x, 0, SPEED)

		else:
			# Menyerang di tanah: diam
			velocity.x = move_toward(velocity.x, 0, SPEED)

	else:

		# Jump (mendukung double jump)
		if Input.is_action_just_pressed("ui_accept") and jump_count < MAX_JUMPS:
			velocity.y = JUMP_VELOCITY
			jump_count += 1
			player_ui.play("jump")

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

	# Dash di udara hanya 1x per lompatan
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
# MAGIC / FIREBALL
# ==================================

func start_magic() -> void:
	if is_casting or is_attacking or is_dashing:
		return

	if fireball_scene == null:
		print("Fireball Scene belum diatur!")
		return

	if fire_point == null:
		print("FireballSpawn tidak ditemukan!")
		return

	is_casting = true

	var direction = -1 if player_ui.flip_h else 1

	player_ui.play("magic")

	await get_tree().create_timer(0.5).timeout

	if not is_inside_tree() or is_dead:
		return

	fire_point.position.x = abs(fire_point.position.x) * direction

	var fireball = fireball_scene.instantiate()
	get_tree().current_scene.add_child(fireball)

	fireball.global_position = fire_point.global_position
	fireball.direction = direction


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

	# Mengakhiri magic
	if is_casting and player_ui.animation == "magic":

		is_casting = false


# ==================================
# HEALTH
# ==================================

func take_damage(amount: int) -> void:
	if invincible or is_dead:
		return

	health -= amount
	health_changed.emit(health, MAX_HEALTH)
	print("Player HP: ", health)

	if health <= 0:
		die()
		return

	invincible = true
	player_ui.modulate = Color(1, 1, 1, 0.5)
	await get_tree().create_timer(0.8).timeout
	player_ui.modulate = Color.WHITE
	invincible = false


func set_checkpoint(pos: Vector2) -> void:
	respawn_position = pos
	print("Checkpoint disimpan: ", pos)


func fall_respawn() -> void:
	if is_dead:
		return

	# Jatuh selalu mengurangi 1 love (mengabaikan invincible)
	health -= 1
	health_changed.emit(health, MAX_HEALTH)
	print("Player HP: ", health)

	if health <= 0:
		die()
		return

	# Pindah ke checkpoint dan reset semua state
	global_position = respawn_position
	velocity = Vector2.ZERO
	jump_count = 0
	has_air_dashed = false
	is_dashing = false
	is_attacking = false
	is_casting = false
	attack_area.monitoring = false

	# Kebal sebentar setelah respawn
	invincible = true
	player_ui.modulate = Color(1, 1, 1, 0.5)
	await get_tree().create_timer(1.0).timeout
	if is_dead:
		return
	player_ui.modulate = Color.WHITE
	invincible = false


func die() -> void:
	if is_dead:
		return

	is_dead = true
	velocity = Vector2.ZERO
	set_physics_process(false)
	player_ui.modulate = Color.DARK_RED
	await get_tree().create_timer(1.0).timeout
	get_tree().reload_current_scene()
