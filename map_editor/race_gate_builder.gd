#==============================================================================
# Archivo: res://map_editor/race_gate_builder.gd
# Descripción: Constructor reutilizable de líneas/arcos de Partida y Meta
#              (Area3D) tanto para carreteras automáticas como estructuras
#              independientes.
#==============================================================================
class_name RaceGateBuilder
extends RefCounted

const RaceTimerHudScript = preload("res://driving/race_timer_hud.gd")

static func build_gate(gate_type: String, width: float = 8.5, height: float = 4.6, ground_offset: float = 0.0, track_id: String = "", from_road: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "RaceGate_%s" % gate_type
	root.set_meta("gate_type", gate_type)
	root.set_meta("track_id", track_id)
	root.set_meta("from_road", from_road)

	var is_start: bool = (gate_type == "start")
	var accent_col := Color(0.15, 0.88, 0.45) if is_start else (Color(0.95, 0.80, 0.15) if gate_type == "start_finish" else Color(0.96, 0.96, 0.96))
	var post_col := Color(0.20, 0.22, 0.26)

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = post_col
	post_mat.roughness = 0.7

	var banner_mat := StandardMaterial3D.new()
	banner_mat.albedo_color = accent_col
	banner_mat.emission_enabled = true
	banner_mat.emission = accent_col * 0.45
	banner_mat.roughness = 0.45

	var hw := width * 0.5
	for sd in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pbm := BoxMesh.new()
		pbm.size = Vector3(0.45, height, 0.45)
		post.mesh = pbm
		post.position = Vector3(float(sd) * hw, height * 0.5, 0.0)
		post.material_override = post_mat
		root.add_child(post)

		var post_body := StaticBody3D.new()
		post_body.name = "GatePostBody_%s" % ("L" if sd < 0.0 else "R")
		post_body.position = Vector3(float(sd) * hw, 0.0, 0.0)
		post_body.set_meta("is_race_gate", true)
		var post_cs := CollisionShape3D.new()
		var post_bs := BoxShape3D.new()
		post_bs.size = Vector3(0.55, height, 0.55)
		post_cs.shape = post_bs
		post_cs.position = Vector3(0.0, height * 0.5, 0.0)
		post_body.add_child(post_cs)
		root.add_child(post_body)

	var bar := MeshInstance3D.new()
	var bbm := BoxMesh.new()
	bbm.size = Vector3(width + 0.45, 0.85, 0.35)
	bar.mesh = bbm
	bar.position = Vector3(0.0, height - 0.35, 0.0)
	bar.material_override = banner_mat
	root.add_child(bar)

	var line := MeshInstance3D.new()
	var lbm := BoxMesh.new()
	lbm.size = Vector3(width - 0.2, 0.04, 1.1)
	line.mesh = lbm
	line.position = Vector3(0.0, ground_offset + 0.04, 0.0)
	line.material_override = banner_mat
	root.add_child(line)

	var area := Area3D.new()
	area.name = "GateSensor_%s" % gate_type
	area.add_to_group("race_start" if is_start else ("race_start_finish" if gate_type == "start_finish" else "race_finish"))
	area.set_meta("gate_type", gate_type)
	area.set_meta("track_id", track_id)
	area.set_meta("from_road", from_road)
	area.monitoring = true
	area.monitorable = true

	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(width, height, 2.4)
	cs.shape = bs
	cs.position = Vector3(0.0, height * 0.5, 0.0)
	area.add_child(cs)

	var gt := gate_type
	area.body_entered.connect(func(body: Node3D):
		if body is RigidBody3D and (body.name == "Chassis" or body.is_in_group("vehicle")):
			var tid := str(area.get_meta("track_id", ""))
			var is_rd := bool(area.get_meta("from_road", false))
			RaceTimerHudScript.on_gate_crossed(gt, body, tid, is_rd)
	)
	root.add_child(area)
	return root

static func extract_gate_info(collider: Object) -> Dictionary:
	if not (collider is Node):
		return { "found": false }
	var cur: Node = collider as Node
	while cur != null:
		if cur.has_meta("gate_type") and (cur.name.begins_with("RaceGate_") or cur.has_meta("is_placed_structure")):
			return {
				"found": true,
				"gate_type": str(cur.get_meta("gate_type", "")),
				"track_id": str(cur.get_meta("track_id", "")),
				"from_road": bool(cur.get_meta("from_road", false)),
			}
		cur = cur.get_parent()
	return { "found": false }
