## build_materials.gd
## Materiales reutilizables para ghost, rotación, herramientas y cableado en BuildMode.

class_name BuildMaterials
extends RefCounted

static func create_all() -> Dictionary:
	return {
		"ok": _alpha_unshaded(Color(0.3, 1.0, 0.4, 0.40)),
		"bad": _alpha_unshaded(Color(1.0, 0.2, 0.2, 0.40)),
		"rot": _alpha_unshaded(Color(0.2, 0.9, 1.0, 0.55), true, Color(0.0, 0.4, 0.6)),
		"extender": _alpha_unshaded(Color(0.2, 1.0, 0.5, 0.55), true, Color(0.1, 0.5, 0.2)),
		"chisel": _alpha_unshaded(Color(1.0, 0.6, 0.1, 0.55), true, Color(0.6, 0.3, 0.0)),
		"wire_steer": _wire_mat(Color(0.2, 1.0, 0.4), 10, false),
		"wire_steer_inv": _wire_mat(Color(1.0, 0.6, 0.1), 10, false),
		"wire_throttle": _wire_mat(Color(0.2, 0.8, 1.0), 10, false),
		"wire_preview": _wire_mat(Color(1.0, 0.9, 0.2, 0.8), 11, true),
	}

static func _alpha_unshaded(color: Color, emit: bool = false, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emit:
		m.emission_enabled = true
		m.emission = emission
	return m

static func _wire_mat(color: Color, priority: int, alpha: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.render_priority = priority
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
