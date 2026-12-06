class_name DialogueBox
extends CanvasLayer

# Kotak dialog yang dibangun lewat kode (tidak perlu membuat scene).
#
# Cara pakai:
#   var box := DialogueBox.new()
#   add_child(box)
#   await box.say("Nama", "Teks dialog")
#   var pilihan: int = await box.choose("Nama", "Pertanyaan?", ["Ya", "Tidak"])
#   box.queue_free()

signal advanced
signal option_selected(index: int)

const CHARS_PER_SECOND := 45.0

var _panel: PanelContainer
var _speaker: Label
var _text: Label
var _choices: VBoxContainer
var _fade: ColorRect
var _tween: Tween

var _typing := false
var _waiting_advance := false


func _init() -> void:
	layer = 10
	GameState.ensure_interact_action()
	_build_ui()


func _build_ui() -> void:
	# Layar hitam untuk efek fade
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)

	# Panel dialog di bawah layar
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 48
	_panel.offset_right = -48
	_panel.offset_bottom = -24
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.hide()

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.12, 0.93)
	style.border_color = Color(0.45, 0.85, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)

	_speaker = Label.new()
	_speaker.add_theme_font_size_override("font_size", 22)
	_speaker.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))
	box.add_child(_speaker)

	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 20)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(0, 64)
	box.add_child(_text)

	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 6)
	box.add_child(_choices)


# ==================================
# API
# ==================================

# Tampilkan satu baris dialog, tunggu pemain menekan Space / Enter / E / klik
func say(speaker: String, text: String) -> void:
	_clear_choices()
	_show_text(speaker, text)
	_waiting_advance = true
	await advanced
	_waiting_advance = false


# Tampilkan pertanyaan + pilihan. Mengembalikan index pilihan yang dipilih.
func choose(speaker: String, text: String, options: Array[String]) -> int:
	_clear_choices()
	_show_text(speaker, text)

	while _typing:
		await get_tree().process_frame

	var first_button: Button = null
	for i in options.size():
		var index := i
		var button := Button.new()
		button.text = options[i]
		button.add_theme_font_size_override("font_size", 18)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(func(): option_selected.emit(index))
		_choices.add_child(button)
		if first_button == null:
			first_button = button

	if first_button != null:
		first_button.grab_focus()

	var picked: int = await option_selected
	_clear_choices()
	return picked


func fade_out(duration: float = 1.0) -> void:
	_panel.hide()
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, duration)
	await tween.finished


# ==================================
# INTERNAL
# ==================================

func _show_text(speaker: String, text: String) -> void:
	_speaker.text = speaker
	_speaker.visible = speaker != ""
	_text.text = text
	_text.visible_ratio = 0.0
	_panel.show()

	if _tween != null:
		_tween.kill()

	_typing = true
	var duration := maxf(text.length() / CHARS_PER_SECOND, 0.1)
	_tween = create_tween()
	_tween.tween_property(_text, "visible_ratio", 1.0, duration)
	_tween.tween_callback(func(): _typing = false)


func _finish_typing() -> void:
	if _tween != null:
		_tween.kill()
	_text.visible_ratio = 1.0
	_typing = false


func _clear_choices() -> void:
	for child in _choices.get_children():
		child.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not _waiting_advance:
		return

	var pressed := event.is_action_pressed("ui_accept") or event.is_action_pressed("interact")

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true

	if not pressed:
		return

	get_viewport().set_input_as_handled()

	if _typing:
		_finish_typing()
	else:
		advanced.emit()
