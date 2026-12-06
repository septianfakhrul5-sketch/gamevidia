extends CharacterBody2D

signal health_changed(current: int, maximum: int)

# ==================================
# HEALTH SETTINGS
# ==================================

const MAX_HEALTH = 4
var health = MAX_HEALTH
var invincible = false
var is_dead = false
var is_spawning = false
var is_frozen = false      # true saat dialog / cutscene berlangsung

# Nama animasi yang diputar mundur saat muncul dari portal
const SPAWN_ANIMATION = "death"

# Lama frame pertama ditahan sebelum animasi spawn berjalan (detik)
@export var spawn_hold_time: float = 3.0

# Lama layar memudar dari hitam saat level dimulai (0 = tanpa fade)
@export var fade_in_time: float = 1.2

# Portal tempat player muncul. Isi di Inspector (drag node portal ke sini),
# atau masukkan node portal ke group "portal".
@export var spawn_portal: Node2D
# Geser posisi muncul relatif terhadap portal (sesuaikan agar kaki pas di tanah)
@export var spawn_offset: Vector2 = Vector2.ZERO

# Batas jatuh: kalau posisi Y player melewati angka ini, player mati.
# Atur di Inspector sedikit di bawah platform terendah di level kamu.
@export var fall_death_y: float = 2500.0

# Posisi respawn saat jatuh. Awalnya posisi start, lalu berubah tiap kena checkpoint.
var respawn_position: Vector2

# ==================================
# FACING (ARAH HADAP)
# ==================================

# 1 = kanan, -1 = kiri
var facing: int = 1

var base_attack_x: float = 0.0
var base_fire_x: float = 0.0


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

# Efek api saat dash
const GHOST_INTERVAL = 0.035      # jarak waktu antar bayangan api
var ghost_timer = 0.0
var dash_fire: CPUParticles2D
var dash_direction = 1
var has_air_dashed = false


# ==================================
# MAGIC SETTINGS
# ==================================

var is_casting = false
var can_cast = true

const MAGIC_COOLDOWN = 0.8
const FIREBALL_DAMAGE = 20

# Opsional: isi dengan scene fireball sendiri. Kalau kosong, dipakai bola api bawaan (fireball.gd).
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

	# Simpan nilai awal (diasumsikan scene dibuat dengan karakter menghadap kanan)
	base_attack_x = abs(attack_area.position.x)
	base_fire_x = abs(fire_point.position.x)
	_set_facing(1)

	# Pindahkan player ke portal
	var portal := spawn_portal
	if portal == null:
		portal = get_tree().get_first_node_in_group("portal") as Node2D

	if portal != null:
		global_position = portal.global_position + spawn_offset
	else:
		print("PORTAL BELUM DIATUR! Isi 'Spawn Portal' di Inspector Player atau masukkan portal ke group 'portal'.")

	respawn_position = global_position

	attack_area.monitoring = false

	attack_area.body_entered.connect(_on_attack_area_body_entered)

	player_ui.animation_finished.connect(_on_animation_finished)

	_setup_dash_fire()

	ScreenFade.fade_in(self, fade_in_time)

	spawn_from_portal()


# ==================================
# FACING
# ==================================

# Satu-satunya tempat yang mengatur arah hadap.
# Membalik sprite + mencerminkan offset sprite + memindahkan Attack_area & FireballSpawn.
func _set_facing(dir: int) -> void:
	if dir == 0:
		return

	facing = dir

	# Balik lewat scale (di sekitar titik asal node), bukan flip_h (di sekitar tengah frame).
	# Atur Offset sprite sekali di editor sampai badan pas di collision, maka kiri & kanan ikut pas.
	player_ui.flip_h = false
	player_ui.scale.x = absf(player_ui.scale.x) * dir

	attack_area.position.x = base_attack_x * dir
	fire_point.position.x = base_fire_x * dir


# ==================================
# PHYSICS PROCESS
# ==================================

func _physics_process(delta: float) -> void:

	# Sedang keluar dari portal: tidak ada input, gravitasi, atau gerakan
	if is_spawning:
		return

	# Sedang dialog: diam di tempat (gravitasi tetap berlaku)
	if is_frozen:
		velocity.x = 0
		if not is_on_floor():
			velocity += get_gravity() * delta
		move_and_slide()
		if is_on_floor():
			player_ui.play("idle")
		return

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
			_set_facing(1 if direction > 0 else -1)
			velocity.x = direction * SPEED

		else:
			velocity.x = move_toward(velocity.x, 0, SPEED)

	move_and_slide()

	# Bayangan api yang tertinggal saat dash
	if is_dashing:
		ghost_timer -= delta
		if ghost_timer <= 0.0:
			ghost_timer = GHOST_INTERVAL
			_spawn_dash_ghost()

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

	# Skill sudah dikorbankan di portal
	if not GameState.has_dash:
		return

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

	dash_direction = facing

	_set_dash_fire(true)

	hit_targets.clear()

	player_ui.play("dash")

	attack_area.monitoring = true

	await get_tree().physics_frame

	for body in attack_area.get_overlapping_bodies():
		apply_damage(body)

	velocity.x = dash_direction * DASH_SPEED

	await get_tree().create_timer(DASH_DURATION).timeout

	is_dashing = false
	_set_dash_fire(false)

	attack_area.monitoring = false

	await get_tree().create_timer(DASH_COOLDOWN).timeout

	can_dash = true


# ==================================
# NORMAL ATTACK
# ==================================

func start_attack(attack_name: String) -> void:

	is_attacking = true

	hit_targets.clear()

	player_ui.play(attack_name)

	attack_area.monitoring = true


# ==================================
# MAGIC / FIREBALL
# ==================================

func start_magic() -> void:
	# Skill sudah dikorbankan di portal
	if not GameState.has_magic:
		return

	if not can_cast or is_casting or is_attacking or is_dashing:
		return

	if fire_point == null:
		print("FireballSpawn tidak ditemukan!")
		return

	is_casting = true
	can_cast = false

	# Arah dikunci saat mulai cast
	var direction := facing

	player_ui.play("magic")

	await get_tree().create_timer(0.5).timeout

	if not is_inside_tree() or is_dead:
		return

	var fireball
	if fireball_scene != null:
		fireball = fireball_scene.instantiate()
	else:
		fireball = Fireball.new()

	get_tree().current_scene.add_child(fireball)

	# Posisi spawn mengikuti arah saat cast (dihitung dari posisi dasar)
	fireball.global_position = global_position + Vector2(base_fire_x * direction, fire_point.position.y)
	if "damage" in fireball:
		fireball.damage = FIREBALL_DAMAGE
	fireball.direction = direction

	await get_tree().create_timer(MAGIC_COOLDOWN).timeout
	can_cast = true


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
	if invincible or is_dead or is_frozen:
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


func spawn_from_portal() -> void:
	is_spawning = true
	invincible = true
	velocity = Vector2.ZERO

	var frames := player_ui.sprite_frames

	# Kalau animasi tidak ada, lewati intro supaya player tidak macet
	if frames == null or not frames.has_animation(SPAWN_ANIMATION):
		push_warning("Animasi '%s' tidak ditemukan." % SPAWN_ANIMATION)
		is_spawning = false
		invincible = false
		return

	# Pastikan tidak looping
	frames.set_animation_loop(SPAWN_ANIMATION, false)

	# Tahan frame pertama (karena diputar mundur, frame pertama = frame terakhir "death")
	player_ui.stop()
	player_ui.animation = SPAWN_ANIMATION
	player_ui.set_frame_and_progress(frames.get_frame_count(SPAWN_ANIMATION) - 1, 0.0)

	await get_tree().create_timer(spawn_hold_time).timeout

	# Lanjutkan animasi mundur
	player_ui.play_backwards(SPAWN_ANIMATION)

	# Hitung durasi dari data animasi (tidak bergantung pada sinyal animation_finished)
	var total_frames := 0.0
	for i in frames.get_frame_count(SPAWN_ANIMATION):
		total_frames += frames.get_frame_duration(SPAWN_ANIMATION, i)

	var speed := frames.get_animation_speed(SPAWN_ANIMATION) * absf(player_ui.speed_scale)
	var duration := total_frames / maxf(speed, 0.01)

	await get_tree().create_timer(duration + 0.05).timeout

	is_spawning = false
	invincible = false


# ==================================
# EFEK DASH BERAPI
# ==================================

func _setup_dash_fire() -> void:
	dash_fire = CPUParticles2D.new()
	dash_fire.emitting = false
	dash_fire.amount = 45
	dash_fire.lifetime = 0.45
	dash_fire.local_coords = false          # api tertinggal di dunia, tidak ikut bergerak
	dash_fire.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	dash_fire.emission_sphere_radius = 14.0
	dash_fire.spread = 20.0
	dash_fire.gravity = Vector2(0, -60)     # api naik pelan
	dash_fire.initial_velocity_min = 40.0
	dash_fire.initial_velocity_max = 120.0
	dash_fire.scale_amount_min = 4.0
	dash_fire.scale_amount_max = 8.0
	dash_fire.z_index = 1

	# Warna: kuning terang -> oranye -> merah -> hilang
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.95, 0.5, 1.0),
		Color(1.0, 0.55, 0.1, 0.9),
		Color(0.85, 0.12, 0.02, 0.6),
		Color(0.3, 0.0, 0.0, 0.0),
	])
	dash_fire.color_ramp = ramp

	# Mode blend "Add" membuat api tampak bercahaya
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	dash_fire.material = glow

	add_child(dash_fire)


func _set_dash_fire(on: bool) -> void:
	if dash_fire == null:
		return

	if on:
		dash_fire.direction = Vector2(-dash_direction, 0)
		ghost_timer = 0.0
	dash_fire.emitting = on


func _spawn_dash_ghost() -> void:
	var frames := player_ui.sprite_frames
	if frames == null or not frames.has_animation(player_ui.animation):
		return

	var ghost := Sprite2D.new()
	ghost.texture = frames.get_frame_texture(player_ui.animation, player_ui.frame)
	ghost.centered = player_ui.centered
	ghost.offset = player_ui.offset
	ghost.flip_h = facing < 0
	ghost.texture_filter = player_ui.texture_filter
	ghost.modulate = Color(1.0, 0.55, 0.15, 0.7)

	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ghost.material = glow

	# Taruh tepat di belakang player (urutan gambar), bukan di atasnya
	var parent := get_parent()
	parent.add_child(ghost)
	parent.move_child(ghost, get_index())

	ghost.global_position = player_ui.global_position
	ghost.global_scale = Vector2(absf(player_ui.global_scale.x), absf(player_ui.global_scale.y))

	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate", Color(0.9, 0.1, 0.0, 0.0), 0.3)
	tween.tween_callback(ghost.queue_free)


func set_frozen(value: bool) -> void:
	is_frozen = value
	if value:
		velocity.x = 0


# Dipakai portal akhir: player hanya boleh berinteraksi saat diam di tanah
func can_interact() -> bool:
	return is_on_floor() and not (is_dashing or is_attacking or is_casting or is_spawning or is_dead or is_frozen)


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
	_set_dash_fire(false)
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
	_set_dash_fire(false)
	velocity = Vector2.ZERO
	set_physics_process(false)
	player_ui.modulate = Color.DARK_RED
	await get_tree().create_timer(1.0).timeout
	get_tree().reload_current_scene()
