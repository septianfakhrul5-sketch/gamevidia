extends Node

# Cerita pembuka: layar hitam, teks muncul satu per satu, lalu pindah ke level pertama.
#
# Pasang pada scene baru dengan root bertipe Node (misalnya intro.tscn),
# isi "Next Scene Path" dengan level pertama, lalu jadikan scene ini Main Scene.
# Menjalankan level langsung (F6) otomatis melewati cerita ini.

@export_file("*.tscn") var next_scene_path: String = ""

@export var lines: Array[String] = [
	"Di tepi hutan kristal, hiduplah seorang penyihir bersama anaknya.",
	"Tawa kecil anaknya lebih berharga daripada seluruh sihir yang ia miliki.",
	"Hingga suatu malam, kabut hitam turun dari langit. Saat fajar tiba, anaknya telah lenyap.",
	"Di balik awan, ada gerbang kuno yang menuntut bayaran dari siapa pun yang melintas.",
	"Sang penyihir tahu harganya. Dan ia tetap melangkah.",
]

# Baris terakhir, ditampilkan dengan warna berbeda
@export var final_line: String = "Demi anaknya, ia rela melepaskan segalanya."

@export var chars_per_second: float = 40.0
@export var fade_time: float = 0.5
# Detik menunggu sebelum lanjut otomatis setelah teks selesai (0 = harus ditekan)
@export var auto_advance_delay: float = 2.5

signal advance

var _label: Label
var _hint: Label
var _tween: Tween

var _typing := false
var _waiting := false
var _wait_id := 0
var _skipped := false


func _ready() -> void:
	GameState.reset()
	GameState.ensure_interact_action()
	_build_ui()
	_play()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)

	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 120
	_label.offset_right = -120
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 28)
	_label.modulate.a = 0.0
	layer.add_child(_label)

	_hint = Label.new()
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -48
	_hint.offset_bottom = -16
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text = "Space / E / klik: lanjut      Esc: lewati"
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", Color(0.5, 0.5, 0.55))
	layer.add_child(_hint)


func _play() -> void:
	await get_tree().create_timer(0.6).timeout

	var all_lines: Array[String] = lines.duplicate()
	if final_line != "":
		all_lines.append(final_line)

	for i in all_lines.size():
		if _skipped:
			break
		var is_last := final_line != "" and i == all_lines.size() - 1
		await _show_line(all_lines[i], is_last)

	await _finish()


func _show_line(text: String, highlight: bool) -> void:
	_label.text = text
	_label.visible_ratio = 0.0
	_label.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0) if highlight else Color.WHITE)

	# Muncul perlahan
	var fade_in := create_tween()
	fade_in.tween_property(_label, "modulate:a", 1.0, fade_time)

	# Efek mengetik
	_typing = true
	_tween = create_tween()
	_tween.tween_property(_label, "visible_ratio", 1.0, maxf(text.length() / chars_per_second, 0.1))
	_tween.tween_callback(func(): _typing = false)

	while _typing:
		await get_tree().process_frame

	if _skipped:
		return

	await _wait_advance()

	# Memudar sebelum baris berikutnya
	var fade_out := create_tween()
	fade_out.tween_property(_label, "modulate:a", 0.0, fade_time)
	await fade_out.finished


func _wait_advance() -> void:
	_wait_id += 1
	var my_id := _wait_id
	_waiting = true

	if auto_advance_delay > 0.0:
		get_tree().create_timer(auto_advance_delay).timeout.connect(func():
			if _waiting and _wait_id == my_id:
				advance.emit()
		)

	await advance
	_waiting = false


func _finish() -> void:
	if _label.modulate.a > 0.0:
		var t := create_tween()
		t.tween_property(_label, "modulate:a", 0.0, fade_time)
		await t.finished

	await get_tree().create_timer(0.4).timeout

	if next_scene_path != "":
		get_tree().change_scene_to_file(next_scene_path)
	else:
		print("next_scene_path belum diatur di intro_story.")


func _finish_typing() -> void:
	if _tween != null:
		_tween.kill()
	_label.visible_ratio = 1.0
	_typing = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_skipped = true
		_finish_typing()
		if _waiting:
			advance.emit()
		return

	var pressed := event.is_action_pressed("ui_accept") or event.is_action_pressed("interact")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true

	if not pressed:
		return

	get_viewport().set_input_as_handled()

	if _typing:
		_finish_typing()
	elif _waiting:
		advance.emit()
