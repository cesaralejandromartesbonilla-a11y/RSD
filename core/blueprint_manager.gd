## blueprint_manager.gd
## Administrador del sistema de guardado y carga de planos (Blueprints) para RSD.
## Almacena los vehículos en `user://blueprints/` con metadatos y el formato de piezas
## de Screw Drivers (`type_x_y_z_dir_rot`).
## Compatible con format_version 1 (macro-celdas) y format_version 2 (micro-voxeles).

class_name BlueprintManager
extends RefCounted

const BLUEPRINTS_DIR := "user://blueprints"
const EXTENSION := ".rsd"
const FORMAT_VERSION: int = 2

const PartData = preload("res://core/part_data.gd")
const PowertrainSolver = preload("res://core/powertrain_solver.gd")

class BlueprintMeta:
	var name: String = ""
	var file_path: String = ""
	var part_count: int = 0
	var total_weight: float = 0.0
	var gear_ratio: float = 1.0
	var powertrain_summary: String = ""
	var timestamp: int = 0
	var is_preset: bool = false
	var format_version: int = FORMAT_VERSION

## Convierte una cadena de plano en format_version 1 (macro) a format_version 2 (micro-voxeles).
## Multiplica las coordenadas X, Y, Z por PartData.SUBDIVISIONS (3).
static func convert_v1_string_to_v2(bp_str: String) -> String:
	var lines := bp_str.split("\n", false)
	var new_lines: PackedStringArray = []
	for line in lines:
		var trimmed := line.strip_edges()
		if trimmed.is_empty():
			continue
		var tokens := trimmed.split("_")
		if tokens.size() >= 6:
			var part_type := tokens[0]
			var x := int(tokens[1]) * PartData.SUBDIVISIONS
			var y := int(tokens[2]) * PartData.SUBDIVISIONS
			var z := int(tokens[3]) * PartData.SUBDIVISIONS
			var dir := tokens[4]
			var rot := tokens[5]
			if tokens.size() >= 7:
				var len_vox := tokens[6]
				new_lines.append("%s_%d_%d_%d_%s_%s_%s" % [part_type, x, y, z, dir, rot, len_vox])
			else:
				new_lines.append("%s_%d_%d_%d_%s_%s" % [part_type, x, y, z, dir, rot])
		else:
			new_lines.append(trimmed)
	return "\n".join(new_lines)

## Asegura que el directorio user://blueprints exista e instala los presets iniciales si está vacío.
static func ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(BLUEPRINTS_DIR):
		DirAccess.make_dir_recursive_absolute(BLUEPRINTS_DIR)
	install_default_presets_if_needed()

## Guarda el estado actual del grafo del vehículo como blueprint.
static func save_blueprint(bp_name: String, graph: Node) -> bool:
	ensure_dir()
	var clean_name := _sanitize_name(bp_name)
	if clean_name.is_empty():
		push_error("[BlueprintManager] Nombre de plano inválido")
		return false

	var all_configs := graph.call("get_all_configs") as Array
	if all_configs.is_empty():
		push_warning("[BlueprintManager] No se puede guardar un vehículo vacío")
		return false

	# Resolver telemetría y metadatos
	var wheels: Array[PartConfig] = []
	var typed_configs: Array[PartConfig] = []
	for c: Variant in all_configs:
		var cfg := c as PartConfig
		typed_configs.append(cfg)
		if PartData.is_wheel(cfg.part_type):
			wheels.append(cfg)

	var chain_pairs: Array = graph.chain_links if "chain_links" in graph else []
	var pt_res: PowertrainSolver.PowertrainResult = PowertrainSolver.solve(typed_configs, wheels, chain_pairs)

	var serialized_chains: Array[Dictionary] = []
	for pair in chain_pairs:
		if pair is Dictionary and pair.has("a") and pair.has("b"):
			var pa: Vector3i = pair["a"]
			var pb: Vector3i = pair["b"]
			serialized_chains.append({ "ax": pa.x, "ay": pa.y, "az": pa.z, "bx": pb.x, "by": pb.y, "bz": pb.z })
	var bp_string: String = graph.call("to_blueprint_string")
	var weight: float = float(graph.get("total_weight"))

	var input_wires: Array[Dictionary] = []
	if graph.has_method("get_input_wires"):
		input_wires = graph.call("get_input_wires")

	var track_pairs: Array = graph.track_links if "track_links" in graph else []
	var serialized_tracks: Array[Dictionary] = []
	for tpair in track_pairs:
		if tpair is Dictionary and tpair.has("a") and tpair.has("b"):
			var tpa: Vector3i = tpair["a"]
			var tpb: Vector3i = tpair["b"]
			serialized_tracks.append({ "ax": tpa.x, "ay": tpa.y, "az": tpa.z, "bx": tpb.x, "by": tpb.y, "bz": tpb.z })

	var hose_pairs: Array = graph.hose_links if "hose_links" in graph else []
	var serialized_hoses: Array[Dictionary] = []
	for hpair in hose_pairs:
		if hpair is Dictionary and hpair.has("a") and hpair.has("b"):
			var hpa: Vector3i = hpair["a"]
			var hpb: Vector3i = hpair["b"]
			serialized_hoses.append({
				"ax": hpa.x, "ay": hpa.y, "az": hpa.z, "port_a": str(hpair.get("port_a", "")),
				"bx": hpb.x, "by": hpb.y, "bz": hpb.z, "port_b": str(hpair.get("port_b", "")),
				"port_type": int(hpair.get("port_type", 1))
			})

	var serialized_settings: Array[Dictionary] = []
	if "part_settings" in graph:
		for spos in graph.part_settings.keys():
			if spos is Vector3i:
				var sdict: Dictionary = graph.part_settings[spos].duplicate()
				sdict["_x"] = spos.x; sdict["_y"] = spos.y; sdict["_z"] = spos.z
				serialized_settings.append(sdict)

	var data := {
		"format_version": FORMAT_VERSION,
		"name": clean_name,
		"timestamp": int(Time.get_unix_time_from_system()),
		"part_count": all_configs.size(),
		"total_weight": weight,
		"gear_ratio": pt_res.total_ratio,
		"powertrain_summary": pt_res.powertrain_summary,
		"input_wires": input_wires,
		"chain_links": serialized_chains,
		"track_links": serialized_tracks,
		"hose_links": serialized_hoses,
		"part_settings": serialized_settings,
		"blueprint_string": bp_string
	}

	var file_path := "%s/%s%s" % [BLUEPRINTS_DIR, clean_name, EXTENSION]
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		push_error("[BlueprintManager] No se pudo escribir archivo: %s" % file_path)
		return false

	file.store_string(JSON.stringify(data, "  "))
	file.close()
	print("[BlueprintManager] ✅ Guardado exitoso: %s (%d piezas)" % [file_path, all_configs.size()])
	return true

## Carga un blueprint desde disco al VehicleGraph.
static func load_blueprint(bp_name_or_path: String, graph: Node) -> bool:
	var path := bp_name_or_path
	if not path.begins_with("user://") and not path.begins_with("res://"):
		path = "%s/%s%s" % [BLUEPRINTS_DIR, _sanitize_name(bp_name_or_path), EXTENSION]

	if not FileAccess.file_exists(path):
		push_error("[BlueprintManager] Archivo no existe: %s" % path)
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[BlueprintManager] Error al abrir: %s" % path)
		return false

	var content := file.get_as_text()
	file.close()

	# Probar formato JSON con metadatos
	var json := JSON.new()
	if json.parse(content) == OK and json.data is Dictionary:
		var dict := json.data as Dictionary
		var version: int = int(dict.get("format_version", 1))
		var bp_str: String = dict.get("blueprint_string", "")
		if not bp_str.is_empty():
			if version < 2:
				bp_str = convert_v1_string_to_v2(bp_str)
			var ok: bool = bool(graph.call("from_blueprint_string", bp_str))
			if ok:
				if dict.has("input_wires") and graph.has_method("set_input_wires"):
					graph.call("set_input_wires", dict["input_wires"])
				elif graph.has_method("get_input_bus"):
					var bus = graph.call("get_input_bus")
					if bus != null:
						bus.generate_default_wires(graph.call("get_all_configs"))
				if dict.has("chain_links") and graph.has_method("add_chain_link"):
					for cpair in dict["chain_links"]:
						if cpair is Dictionary:
							var pa := Vector3i(int(cpair.get("ax", 0)), int(cpair.get("ay", 0)), int(cpair.get("az", 0)))
							var pb := Vector3i(int(cpair.get("bx", 0)), int(cpair.get("by", 0)), int(cpair.get("bz", 0)))
							graph.call("add_chain_link", pa, pb)
				if dict.has("track_links") and graph.has_method("add_track_link"):
					for tpair in dict["track_links"]:
						if tpair is Dictionary:
							var tpa := Vector3i(int(tpair.get("ax", 0)), int(tpair.get("ay", 0)), int(tpair.get("az", 0)))
							var tpb := Vector3i(int(tpair.get("bx", 0)), int(tpair.get("by", 0)), int(tpair.get("bz", 0)))
							graph.call("add_track_link", tpa, tpb)
				if dict.has("hose_links") and graph.has_method("add_hose_link"):
					for hpair in dict["hose_links"]:
						if hpair is Dictionary:
							var hpa := Vector3i(int(hpair.get("ax", 0)), int(hpair.get("ay", 0)), int(hpair.get("az", 0)))
							var hpb := Vector3i(int(hpair.get("bx", 0)), int(hpair.get("by", 0)), int(hpair.get("bz", 0)))
							graph.call("add_hose_link", hpa, str(hpair.get("port_a", "")), hpb, str(hpair.get("port_b", "")), int(hpair.get("port_type", 1)))
				if dict.has("part_settings") and graph.has_method("set_part_setting"):
					for sdict in dict["part_settings"]:
						if sdict is Dictionary:
							var spos := Vector3i(int(sdict.get("_x", 0)), int(sdict.get("_y", 0)), int(sdict.get("_z", 0)))
							for k in sdict.keys():
								if not str(k).begins_with("_"):
									graph.call("set_part_setting", spos, str(k), sdict[k])
				print("[BlueprintManager] ✅ Cargado con éxito (JSON v%d): %s" % [version, path])
			return ok

	# Fallback a texto plano de líneas tipo_x_y_z_dir_rot
	# Intentar carga directa; si falla por incompatibilidad macro, intentar conversión v1 -> v2
	var ok_raw: bool = bool(graph.call("from_blueprint_string", content))
	if not ok_raw:
		var converted := convert_v1_string_to_v2(content)
		ok_raw = bool(graph.call("from_blueprint_string", converted))
	if ok_raw:
		if graph.has_method("get_input_bus"):
			var bus = graph.call("get_input_bus")
			if bus != null:
				bus.generate_default_wires(graph.call("get_all_configs"))
		print("[BlueprintManager] ✅ Cargado con éxito (Raw): %s" % path)
	return ok_raw

## Lista todos los blueprints disponibles en user://blueprints.
static func list_blueprints() -> Array[BlueprintMeta]:
	ensure_dir()
	var list: Array[BlueprintMeta] = []

	var dir := DirAccess.open(BLUEPRINTS_DIR)
	if dir == null:
		return list

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(EXTENSION):
			var full_path := "%s/%s" % [BLUEPRINTS_DIR, file_name]
			var meta := _read_metadata(full_path, file_name.trim_suffix(EXTENSION))
			if meta != null:
				list.append(meta)
		file_name = dir.get_next()
	dir.list_dir_end()

	# Ordenar los más recientes primero
	list.sort_custom(func(a: BlueprintMeta, b: BlueprintMeta) -> bool:
		return a.timestamp > b.timestamp
	)

	return list

## Elimina un blueprint de user://blueprints.
static func delete_blueprint(bp_name: String) -> bool:
	var clean := _sanitize_name(bp_name)
	var path := "%s/%s%s" % [BLUEPRINTS_DIR, clean, EXTENSION]
	if FileAccess.file_exists(path):
		var err := DirAccess.remove_absolute(path)
		return err == OK
	return false

## Lee los metadatos de un archivo sin instanciar la física.
static func _read_metadata(path: String, fallback_name: String) -> BlueprintMeta:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null

	var content := file.get_as_text()
	file.close()

	var meta := BlueprintMeta.new()
	meta.file_path = path
	meta.name = fallback_name

	var json := JSON.new()
	if json.parse(content) == OK and json.data is Dictionary:
		var d := json.data as Dictionary
		meta.format_version = int(d.get("format_version", 1))
		meta.name = d.get("name", fallback_name)
		meta.part_count = int(d.get("part_count", 0))
		meta.total_weight = float(d.get("total_weight", 0.0))
		meta.gear_ratio = float(d.get("gear_ratio", 1.0))
		meta.powertrain_summary = str(d.get("powertrain_summary", "Directa 1.0:1"))
		meta.timestamp = int(d.get("timestamp", 0))
		meta.is_preset = bool(d.get("is_preset", false))
	else:
		# Archivo plano
		var lines := content.split("\n", false)
		meta.format_version = 1
		meta.part_count = lines.size()
		meta.powertrain_summary = "Formato RSD Plano"

	return meta

## Limpia caracteres no válidos para nombres de archivo.
static func _sanitize_name(raw_name: String) -> String:
	var clean := raw_name.strip_edges()
	for ch in ["\\", "/", ":", "*", "?", "\"", "<", ">", "|"]:
		clean = clean.replace(ch, "_")
	return clean

## Instala vehículos preset listos para conducir y aprender engranajes.
static func install_default_presets_if_needed() -> void:
	# BP-01: Coche Básico Directo 1:1
	var p1_path := "%s/01_Coche_Basico%s" % [BLUEPRINTS_DIR, EXTENSION]
	_write_preset(
		p1_path,
		"01 Coche Básico (Directo 2WD)",
		"⚙️ 2WD Directa 1.0:1",
		1.0,
		"9_0_3_0_0_0\n9_0_3_-3_1_0\n23_0_3_3_1_0\n15_0_3_-3_1_0_7\n15_0_3_3_1_0_7\n32_-3_3_-3_1_0_3\n32_3_3_-3_1_0_3\n32_-3_3_3_1_0_3\n32_3_3_3_1_0_3"
	)

	# BP-02: Kart Reducción 3:1 (Gran Par)
	var p2_path := "%s/02_Kart_Reduccion_3_1%s" % [BLUEPRINTS_DIR, EXTENSION]
	_write_preset(
		p2_path,
		"02 Kart Reducción 3:1 (Gran Par)",
		"⚙️ 2WD Reducción 3.0:1 (Torque ×3.0) 🚀",
		3.0,
		"9_-3_3_-3_1_0\n9_-3_3_0_0_0\n9_-3_3_3_1_0\n9_3_3_-3_1_0\n9_3_3_0_0_0\n9_3_3_3_1_0\n9_0_3_0_0_0\n9_-3_6_3_0_0\n9_3_6_3_0_0\n23_-3_9_3_1_0\n9_3_9_3_0_0\n21_0_9_3_1_0\n22_0_3_3_1_0\n15_0_3_-3_1_0_13\n15_0_3_3_1_0_13\n32_-6_3_-3_1_0_3\n32_6_3_-3_1_0_3\n32_-6_3_3_1_0_3\n32_6_3_3_1_0_3"
	)

	# BP-03: Supercar Overdrive (Alta Velocidad)
	var p3_path := "%s/03_Supercar_Overdrive%s" % [BLUEPRINTS_DIR, EXTENSION]
	_write_preset(
		p3_path,
		"03 Supercar Overdrive (Alta Velocidad)",
		"⚙️ 2WD Overdrive 0.33:1 (Velocidad ×3.0) ⚡",
		0.333333,
		"9_-3_3_-6_1_0\n9_-3_3_-3_1_0\n9_-3_3_0_0_0\n9_-3_3_3_1_0\n9_3_3_-6_1_0\n9_3_3_-3_1_0\n9_3_3_0_0_0\n9_3_3_3_1_0\n9_0_3_0_0_0\n9_-3_6_3_0_0\n9_3_6_3_0_0\n23_-3_9_3_1_0\n9_3_9_3_0_0\n22_0_9_3_1_0\n21_0_3_3_1_0\n15_0_3_-6_1_0_13\n15_0_3_3_1_0_13\n32_-6_3_-6_1_0_3\n32_6_3_-6_1_0_3\n32_-6_3_3_1_0_3\n32_6_3_3_1_0_3"
	)

	# BP-04: Dyno Estrés de Engranajes
	var p4_path := "%s/04_Dyno_Estres_Engranajes%s" % [BLUEPRINTS_DIR, EXTENSION]
	_write_preset(
		p4_path,
		"04 Dyno Estrés de Engranajes",
		"⚙️ Dyno de Engranajes Reducción 3.0:1 (Carga Máxima)",
		3.0,
		"9_-3_3_-3_1_0\n9_-3_3_0_0_0\n9_-3_3_3_1_0\n9_3_3_-3_1_0\n9_3_3_0_0_0\n9_3_3_3_1_0\n9_0_3_0_0_0\n9_-3_6_3_0_0\n9_3_6_3_0_0\n23_-3_9_3_1_0\n9_3_9_3_0_0\n21_0_9_3_1_0\n22_0_3_3_1_0\n15_0_3_-3_1_0_13\n15_0_3_3_1_0_13\n32_-6_3_-3_1_0_3\n32_6_3_-3_1_0_3\n32_-6_3_3_1_0_3\n32_6_3_3_1_0_3"
	)

	# BP-05: Estabilidad Centro Alto
	var p5_path := "%s/05_Estabilidad_Centro_Alto%s" % [BLUEPRINTS_DIR, EXTENSION]
	_write_preset(
		p5_path,
		"05 Estabilidad Centro Alto",
		"⚠️ Centro de Gravedad Alto (Ensayo de Vuelco)",
		1.0,
		"9_0_3_0_0_0\n9_0_3_-3_1_0\n9_0_6_0_0_0\n9_0_9_0_0_0\n9_0_12_0_0_0\n9_0_15_0_0_0\n23_0_3_3_1_0\n15_0_3_-3_1_0_7\n15_0_3_3_1_0_7\n32_-3_3_-3_1_0_3\n32_3_3_-3_1_0_3\n32_-3_3_3_1_0_3\n32_3_3_3_1_0_3"
	)

static func _write_preset(path: String, p_name: String, summary: String, ratio: float, bp_lines: String) -> void:
	var lines := bp_lines.split("\n", false)
	# Si ya existe y está actualizado con el blueprint_string exacto y FORMAT_VERSION, no sobreescribir
	if FileAccess.file_exists(path):
		var f_read := FileAccess.open(path, FileAccess.READ)
		if f_read != null:
			var txt := f_read.get_as_text()
			f_read.close()
			var json := JSON.new()
			if json.parse(txt) == OK and json.data is Dictionary:
				var d := json.data as Dictionary
				if int(d.get("format_version", 0)) == FORMAT_VERSION and str(d.get("blueprint_string", "")) == bp_lines:
					return
	var data := {
		"format_version": FORMAT_VERSION,
		"name": p_name,
		"timestamp": int(Time.get_unix_time_from_system()),
		"part_count": lines.size(),
		"total_weight": float(lines.size()) * 1.5,
		"gear_ratio": ratio,
		"powertrain_summary": summary,
		"is_preset": true,
		"blueprint_string": bp_lines
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "  "))
		f.close()
