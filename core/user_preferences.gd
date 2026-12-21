## user_preferences.gd
## Persistencia ligera de preferencias del jugador (user://settings.cfg).

class_name UserPreferences
extends RefCounted

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_PHYSICS := "physics"
const KEY_MODE := "mode"

static func load_physics_mode(path: String = SETTINGS_PATH) -> String:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return "sim"
	var mode := str(cfg.get_value(SECTION_PHYSICS, KEY_MODE, "sim"))
	return "arcade" if mode == "arcade" else "sim"

static func save_physics_mode(mode: String, path: String = SETTINGS_PATH) -> void:
	var clean_mode := "arcade" if mode == "arcade" else "sim"
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION_PHYSICS, KEY_MODE, clean_mode)
	cfg.save(path)
