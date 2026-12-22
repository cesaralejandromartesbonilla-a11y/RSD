## user_preferences.gd
## Persistencia ligera de preferencias del jugador (user://settings.cfg).

class_name UserPreferences
extends RefCounted

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_PHYSICS := "physics"
const KEY_MODE := "mode"

const SECTION_GAME_FEEL := "game_feel"
const KEY_STEER_SENSITIVITY := "steer_sensitivity"
const KEY_AIR_CONTROL := "air_control"
const KEY_SUSPENSION_STIFFNESS := "suspension_stiffness"

## Valores por defecto y rangos de los ajustes rápidos de game feel (Arcade A4).
const GAME_FEEL_DEFAULTS := {
	"steer_sensitivity": 1.0,
	"air_control": 1.0,
	"suspension_stiffness": 1.0,
}
const GAME_FEEL_MIN := {
	"steer_sensitivity": 0.5,
	"air_control": 0.0,
	"suspension_stiffness": 0.6,
}
const GAME_FEEL_MAX := {
	"steer_sensitivity": 1.5,
	"air_control": 2.0,
	"suspension_stiffness": 1.6,
}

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

## Carga los ajustes de game feel con clamp a los rangos válidos.
## Un archivo ausente o corrupto devuelve los defaults sin fallar.
static func load_game_feel(path: String = SETTINGS_PATH) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return GAME_FEEL_DEFAULTS.duplicate()
	return {
		"steer_sensitivity": clampf(
			float(cfg.get_value(SECTION_GAME_FEEL, KEY_STEER_SENSITIVITY, GAME_FEEL_DEFAULTS["steer_sensitivity"])),
			GAME_FEEL_MIN["steer_sensitivity"], GAME_FEEL_MAX["steer_sensitivity"]),
		"air_control": clampf(
			float(cfg.get_value(SECTION_GAME_FEEL, KEY_AIR_CONTROL, GAME_FEEL_DEFAULTS["air_control"])),
			GAME_FEEL_MIN["air_control"], GAME_FEEL_MAX["air_control"]),
		"suspension_stiffness": clampf(
			float(cfg.get_value(SECTION_GAME_FEEL, KEY_SUSPENSION_STIFFNESS, GAME_FEEL_DEFAULTS["suspension_stiffness"])),
			GAME_FEEL_MIN["suspension_stiffness"], GAME_FEEL_MAX["suspension_stiffness"]),
	}

## Persiste los ajustes clampeados. Devuelve el diccionario realmente guardado.
static func save_game_feel(settings: Dictionary, path: String = SETTINGS_PATH) -> Dictionary:
	var clean := {
		"steer_sensitivity": clampf(
			float(settings.get("steer_sensitivity", GAME_FEEL_DEFAULTS["steer_sensitivity"])),
			GAME_FEEL_MIN["steer_sensitivity"], GAME_FEEL_MAX["steer_sensitivity"]),
		"air_control": clampf(
			float(settings.get("air_control", GAME_FEEL_DEFAULTS["air_control"])),
			GAME_FEEL_MIN["air_control"], GAME_FEEL_MAX["air_control"]),
		"suspension_stiffness": clampf(
			float(settings.get("suspension_stiffness", GAME_FEEL_DEFAULTS["suspension_stiffness"])),
			GAME_FEEL_MIN["suspension_stiffness"], GAME_FEEL_MAX["suspension_stiffness"]),
	}
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION_GAME_FEEL, KEY_STEER_SENSITIVITY, clean["steer_sensitivity"])
	cfg.set_value(SECTION_GAME_FEEL, KEY_AIR_CONTROL, clean["air_control"])
	cfg.set_value(SECTION_GAME_FEEL, KEY_SUSPENSION_STIFFNESS, clean["suspension_stiffness"])
	cfg.save(path)
	return clean
