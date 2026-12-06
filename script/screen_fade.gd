class_name ScreenFade
extends RefCounted

# Efek layar: memudar dari hitam ke tampilan game.
# Dipanggil dari node mana pun yang sudah berada di scene.

static func fade_in(host: Node, duration: float = 1.0) -> void:
	if duration <= 0.0:
		return

	var layer := CanvasLayer.new()
	layer.layer = 100

	var rect := ColorRect.new()
	rect.color = Color.BLACK
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)

	# Ditambahkan langsung agar frame pertama sudah hitam (tidak ada kedipan)
	host.add_child(layer)

	var tween := layer.create_tween()
	tween.tween_property(rect, "color:a", 0.0, duration)
	tween.tween_callback(layer.queue_free)
