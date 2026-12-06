extends Area2D

# Portal akhir level. Pemain harus mengorbankan satu skill untuk lewat.
#
# Pasang pada Area2D yang punya CollisionShape2D (area di depan portal).
# Pastikan Collision Mask Area2D ini mencakup layer milik Player.

@export_file("*.tscn") var next_level_path: String = ""
@export var portal_name: String = "Penjaga Gerbang"
@export var prompt_text: String = "[E] Mendekati gerbang"
@export var prompt_offset: Vector2 = Vector2(-70, -150)

@export var intro_lines: Array[String] = [
	"Akhirnya kau sampai juga, pengembara...",
	"Gerbang ini menuju dunia di baliknya. Namun tak seorang pun melewatinya dengan tangan penuh.",
	"Setiap langkah ke dalam menuntut satu pengorbanan: sebuah kekuatan yang selama ini kau andalkan.",
]

const SKILL_NAMES := {
	"dash": "Dash",
	"magic": "Sihir Api",
}

const SACRIFICE_LINES := {
	"dash": "Kecepatanmu memudar ke dalam cahaya. Kau tak akan bisa menerjang lagi.",
	"magic": "Api di tanganmu padam perlahan. Sihir itu tak akan kembali.",
}

# Skill yang boleh dikorbankan (urutan = urutan tombol)
@export var sacrificable_skills: Array[String] = ["dash", "magic"]

var _player: Node2D = null
var _in_range := false
var _busy := false
var _prompt: Label


func _ready() -> void:
	GameState.ensure_interact_action()

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	_prompt = Label.new()
	_prompt.text = prompt_text
	_prompt.position = prompt_offset
	_prompt.z_index = 100
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.hide()
	add_child(_prompt)


func _process(_delta: float) -> void:
	if _busy or not _in_range or _player == null:
		return

	if Input.is_action_just_pressed("interact") and _player.can_interact():
		_start_interaction()


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player = body
		_in_range = true
		if not _busy:
			_prompt.show()


func _on_body_exited(body: Node2D) -> void:
	if body == _player:
		_in_range = false
		_prompt.hide()


# ==================================
# ALUR INTERAKSI
# ==================================

func _start_interaction() -> void:
	_busy = true
	_prompt.hide()
	_player.set_frozen(true)

	var box := DialogueBox.new()
	add_child(box)
	await get_tree().process_frame

	for line in intro_lines:
		await box.say(portal_name, line)

	var options := _remaining_skills()

	# Tidak ada lagi yang bisa dikorbankan: gerbang terbuka begitu saja
	if options.is_empty():
		await box.say(portal_name, "Kau sudah melepaskan segalanya... Tak ada lagi yang kuminta. Silakan lewat.")
		await _go_next(box)
		return

	while true:
		var labels: Array[String] = []
		for skill in options:
			labels.append("Korbankan %s" % SKILL_NAMES.get(skill, skill))
		labels.append("Aku belum siap...")

		var pick: int = await box.choose(portal_name, "Kekuatan mana yang akan kau lepaskan?", labels)

		# Pemain mundur
		if pick == options.size():
			await box.say(portal_name, "Kembalilah saat kau sudah siap.")
			_end_interaction(box)
			return

		var chosen: String = options[pick]
		var chosen_name: String = SKILL_NAMES.get(chosen, chosen)

		var confirm_options: Array[String] = ["Ya, aku rela", "Tunggu dulu..."]
		var sure: int = await box.choose(portal_name, "%s akan hilang selamanya. Kau yakin?" % chosen_name, confirm_options)

		if sure == 0:
			GameState.sacrifice(chosen)
			await box.say("", SACRIFICE_LINES.get(chosen, "Kekuatan itu lenyap."))
			await box.say(portal_name, "Pengorbananmu diterima. Gerbang terbuka... melangkahlah.")
			await _go_next(box)
			return


func _remaining_skills() -> Array[String]:
	var result: Array[String] = []
	for skill in sacrificable_skills:
		if GameState.has_skill(skill):
			result.append(skill)
	return result


func _go_next(box: DialogueBox) -> void:
	await box.fade_out(1.2)

	# Tahan sebentar di layar hitam supaya perpindahan terasa tenang
	await get_tree().create_timer(0.4).timeout

	if next_level_path != "":
		get_tree().change_scene_to_file(next_level_path)
	else:
		print("next_level_path belum diatur di end_portal.")
		await box.say("", "Perjalananmu berlanjut... (level berikutnya belum dibuat)")


func _end_interaction(box: DialogueBox) -> void:
	box.queue_free()
	_player.set_frozen(false)
	_busy = false
	if _in_range:
		_prompt.show()
