class_name GameState
extends RefCounted

# Menyimpan skill apa saja yang masih dimiliki pemain.
# Pakai variabel static supaya tetap tersimpan saat pindah level atau scene di-reload
# (tidak perlu Autoload). Akan kembali penuh saat game dijalankan ulang.

static var has_dash: bool = true
static var has_magic: bool = true


static func has_skill(skill: String) -> bool:
	match skill:
		"dash":
			return has_dash
		"magic":
			return has_magic
	return false


static func sacrifice(skill: String) -> void:
	match skill:
		"dash":
			has_dash = false
		"magic":
			has_magic = false


# Panggil ini kalau mau memulai permainan baru (mis. dari menu utama)
static func reset() -> void:
	has_dash = true
	has_magic = true


# Membuat action "interact" (tombol E) otomatis kalau belum ada di Input Map
static func ensure_interact_action() -> void:
	if InputMap.has_action("interact"):
		return

	InputMap.add_action("interact")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	InputMap.action_add_event("interact", key)
