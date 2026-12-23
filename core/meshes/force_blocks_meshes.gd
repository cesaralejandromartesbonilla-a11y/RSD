## force_blocks_meshes.gd
## Identidad visual de los 20 bloques de fuerza (PartTypes 380..399, Wave 0).
##
## Convención del vehículo: -Z = adelante, +Y = arriba, +X = derecha.
## Cada malla se construye alrededor del origen del bloque y crece en +X/+Z
## (o +Y para piezas verticales), igual que create_aero_plate_visual().
##
## Materiales propios (no se reutilizan recursos externos):
##   • metal de motor oscuro para cuerpos y soportes
##   • naranja de energía emisivo para toberas y discos activos
##   • gris neutro de sensor para la familia de lógica (394..399)
##   • aleación clara para superficies aerodinámicas (ailerón, deriva, spoiler)

class_name ForceBlocksMeshes
extends RefCounted

const PART_MIN: int = 380
const PART_MAX: int = 402

static var _mats_ready: bool = false
static var _mat_engine: StandardMaterial3D = null
static var _mat_thrust: StandardMaterial3D = null
static var _mat_sensor: StandardMaterial3D = null
static var _mat_alloy: StandardMaterial3D = null
static var _mat_dark: StandardMaterial3D = null
static var _mat_yellow: StandardMaterial3D = null
static var _mat_corner_gray: StandardMaterial3D = null

# ─── API pública ───────────────────────────────────────────────────────────
## Retorna true si el PartType pertenece a la familia de bloques de fuerza.
static func owns(part_type: int) -> bool:
	return part_type >= PART_MIN and part_type <= PART_MAX

## Construye la malla del bloque. Devuelve null si el tipo no es suyo.
static func create_visual(part_type: int, cell_size: float) -> Node3D:
	if not owns(part_type):
		return null
	_init_materials()

	var s: float = cell_size
	if s <= 0.0:
		s = 0.5

	match part_type:
		380: return _build_jet_engine(s)
		381: return _build_jet_gimbal(s)
		382: return _build_rocket_engine(s)
		383: return _build_prop_block(s)
		384: return _build_thruster_space(s)
		385: return _build_hover_block(s)
		386: return _build_air_balloon(s)
		387: return _build_buoyancy_float(s)
		388: return _build_aileron(s)
		389: return _build_wing_fin(s)
		390: return _build_spoiler(s)
		391: return _build_gyro_stabilizer(s)
		392: return _build_air_control(s)
		393: return _build_steer_squeezer(s)
		394: return _build_sensor_speed(s)
		395: return _build_sensor_angle(s)
		396: return _build_sensor_altitude(s)
		397: return _build_logic_and(s)
		398: return _build_logic_or(s)
		399: return _build_logic_not(s)
		400: return _build_pontoon_1x1(s)
		401: return _build_water_turbine(s)
		402: return _build_outboard_motor(s)
	return null

# ─── Materiales ────────────────────────────────────────────────────────────
static func _init_materials() -> void:
	if _mats_ready:
		return
	_mats_ready = true

	_mat_engine = StandardMaterial3D.new()
	_mat_engine.albedo_color = Color(0.24, 0.25, 0.28) # Fundición oscura de motor
	_mat_engine.metallic = 0.78
	_mat_engine.roughness = 0.38

	_mat_dark = StandardMaterial3D.new()
	_mat_dark.albedo_color = Color(0.12, 0.13, 0.15) # Soportes y bujes
	_mat_dark.metallic = 0.55
	_mat_dark.roughness = 0.62

	_mat_thrust = StandardMaterial3D.new()
	_mat_thrust.albedo_color = Color(0.95, 0.45, 0.10) # Naranja de energía
	_mat_thrust.metallic = 0.35
	_mat_thrust.roughness = 0.30
	_mat_thrust.emission_enabled = true
	_mat_thrust.emission = Color(0.95, 0.42, 0.10) * 0.55

	_mat_sensor = StandardMaterial3D.new()
	_mat_sensor.albedo_color = Color(0.58, 0.62, 0.66) # Gris neutro de instrumentación
	_mat_sensor.metallic = 0.30

	_mat_yellow = StandardMaterial3D.new()
	_mat_yellow.albedo_color = Color(0.96, 0.80, 0.12) # Amarillo náutico (pontón / turbina)
	_mat_yellow.metallic = 0.18
	_mat_yellow.roughness = 0.42

	_mat_corner_gray = StandardMaterial3D.new()
	_mat_corner_gray.albedo_color = Color(0.36, 0.39, 0.43) # Gris esquinas de refuerzo
	_mat_corner_gray.metallic = 0.45
	_mat_corner_gray.roughness = 0.55
	_mat_sensor.roughness = 0.45
	_mat_sensor.emission_enabled = true
	_mat_sensor.emission = Color(0.18, 0.55, 0.62) * 0.35

	_mat_alloy = StandardMaterial3D.new()
	_mat_alloy.albedo_color = Color(0.82, 0.84, 0.88) # Aleación clara de superficies
	_mat_alloy.metallic = 0.88
	_mat_alloy.roughness = 0.22

# ─── 380 JET_ENGINE — footprint (1,1,3) ────────────────────────────────────
## Cuerpo cilíndrico a lo largo de Z, toma de aire cónica en -Z y tobera en +Z.
static func _build_jet_engine(s: float) -> Node3D:
	var node := _new_node("JetEngineVisual")
	var z_mid: float = s * 1.0 # Centro del tramo de 3 celdas hacia +Z

	# Cuerpo del compresor
	var body := MeshInstance3D.new()
	body.mesh = _cyl(s * 0.34, s * 0.34, s * 1.75, 20)
	body.rotation = _rot_x(90.0)
	body.position = Vector3(0.0, 0.0, z_mid)
	body.material_override = _mat_engine
	node.add_child(body)

	# Toma de aire: cono apuntando hacia adelante (-Z)
	var intake := MeshInstance3D.new()
	intake.mesh = _cyl(0.0, s * 0.34, s * 0.55, 20)
	intake.rotation = _rot_x(90.0)
	intake.position = Vector3(0.0, 0.0, z_mid - s * 1.05)
	intake.material_override = _mat_engine
	node.add_child(intake)

	# Pivote de montaje superior
	var mount := MeshInstance3D.new()
	mount.mesh = _box(Vector3(s * 0.20, s * 0.22, s * 0.55))
	mount.position = Vector3(0.0, s * 0.36, z_mid)
	mount.material_override = _mat_dark
	node.add_child(mount)

	# Tobera de escape en +Z
	node.add_child(_make_nozzle(Vector3(0.0, 0.0, z_mid + s * 0.92), s * 0.34, s * 0.24, s * 0.42, _mat_thrust))
	return node

# ─── 381 JET_GIMBAL — footprint (2,2,2) ────────────────────────────────────
## Como el jet pero con anillo de cardán que delata la vectorización de empuje.
static func _build_jet_gimbal(s: float) -> Node3D:
	var node := _new_node("JetGimbalVisual")
	var c := Vector3(s * 0.5, s * 0.5, s * 0.5)

	var body := MeshInstance3D.new()
	body.mesh = _cyl(s * 0.46, s * 0.46, s * 1.30, 24)
	body.rotation = _rot_x(90.0)
	body.position = c
	body.material_override = _mat_engine
	node.add_child(body)

	# Anillo de cardán exterior: concéntrico al eje de empuje (plano XY)
	var ring_a := MeshInstance3D.new()
	ring_a.mesh = _build_torus_mesh(s * 0.76, s * 0.07, 28, 8)
	ring_a.rotation = _rot_x(90.0)
	ring_a.position = c + Vector3(0.0, 0.0, -s * 0.32)
	ring_a.material_override = _mat_alloy
	node.add_child(ring_a)

	# Anillo de cardán interior: más pequeño y desplazado tras el cuerpo
	var ring_b := MeshInstance3D.new()
	ring_b.mesh = _build_torus_mesh(s * 0.58, s * 0.06, 24, 8)
	ring_b.rotation = _rot_x(90.0)
	ring_b.position = c + Vector3(0.0, 0.0, s * 0.40)
	ring_b.material_override = _mat_thrust
	node.add_child(ring_b)

	# Ejes laterales del cardán
	for sx in [-1.0, 1.0]:
		var pin := MeshInstance3D.new()
		pin.mesh = _cyl(s * 0.08, s * 0.08, s * 0.30, 8)
		pin.rotation = _rot_z(90.0)
		pin.position = c + Vector3(float(sx) * s * 0.72, 0.0, 0.0)
		pin.material_override = _mat_dark
		node.add_child(pin)

	# Tobera
	node.add_child(_make_nozzle(c + Vector3(0.0, 0.0, s * 0.70), s * 0.40, s * 0.28, s * 0.36, _mat_thrust))
	return node

# ─── 382 ROCKET_ENGINE — footprint (1,1,3) ─────────────────────────────────
## Cilindro largo y estrecho con ojiva y campana de escape (más fino que el jet).
static func _build_rocket_engine(s: float) -> Node3D:
	var node := _new_node("RocketEngineVisual")
	var z_mid: float = s * 1.0

	var body := MeshInstance3D.new()
	body.mesh = _cyl(s * 0.24, s * 0.24, s * 2.20, 18)
	body.rotation = _rot_x(90.0)
	body.position = Vector3(0.0, 0.0, z_mid)
	body.material_override = _mat_alloy
	node.add_child(body)

	# Ojiva ojival en -Z
	var nose := MeshInstance3D.new()
	nose.mesh = _cyl(0.0, s * 0.24, s * 0.60, 18)
	nose.rotation = _rot_x(90.0)
	nose.position = Vector3(0.0, 0.0, z_mid - s * 1.38)
	nose.material_override = _mat_alloy
	node.add_child(nose)

	# Aletas de estabilización traseras
	for i in 3:
		var ang: float = 120.0 * float(i)
		var fin := MeshInstance3D.new()
		fin.mesh = _box(Vector3(s * 0.10, s * 0.34, s * 0.50))
		fin.position = Vector3(0.0, s * 0.26, z_mid + s * 0.95)
		fin.rotation = Vector3(0.0, 0.0, deg_to_rad(ang))
		fin.material_override = _mat_dark
		node.add_child(fin)

	# Campana de escape larga en +Z
	node.add_child(_make_nozzle(Vector3(0.0, 0.0, z_mid + s * 1.18), s * 0.34, s * 0.18, s * 0.40, _mat_thrust))
	return node

# ─── 383 PROP_BLOCK — footprint (1,1,2) ────────────────────────────────────
## Hélice: disco plano en XY con aspas radiales enfrentadas a +Z.
static func _build_prop_block(s: float) -> Node3D:
	var node := _new_node("PropBlockVisual")
	var hub_pos := Vector3(0.0, 0.0, s * 0.85)

	# Cuerpo/soporte trasero
	var body := MeshInstance3D.new()
	body.mesh = _box(Vector3(s * 0.42, s * 0.42, s * 0.70))
	body.position = Vector3(0.0, 0.0, s * 0.30)
	body.material_override = _mat_engine
	node.add_child(body)

	# Buje de la hélice
	var hub := MeshInstance3D.new()
	hub.mesh = _cyl(s * 0.12, s * 0.12, s * 0.26, 12)
	hub.rotation = _rot_x(90.0)
	hub.position = hub_pos
	hub.material_override = _mat_dark
	node.add_child(hub)

	# Disco trasero de la hélice
	var disc := MeshInstance3D.new()
	disc.mesh = _cyl(s * 0.46, s * 0.46, s * 0.06, 24)
	disc.rotation = _rot_x(90.0)
	disc.position = hub_pos + Vector3(0.0, 0.0, -s * 0.08)
	disc.material_override = _mat_thrust
	node.add_child(disc)

	# Aspas radiales (4) en el plano XY
	for i in 4:
		var ang: float = 45.0 + 90.0 * float(i)
		var blade := MeshInstance3D.new()
		blade.mesh = _box(Vector3(s * 0.16, s * 0.72, s * 0.04))
		blade.rotation = Vector3(0.0, 0.0, deg_to_rad(ang))
		blade.position = hub_pos + Vector3(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)), 0.0) * s * 0.36
		blade.material_override = _mat_dark
		node.add_child(blade)
	return node

# ─── 384 THRUSTER_SPACE — footprint (1,1,1) ────────────────────────────────
## Tobera pequeña de maniobra (cono truncado) con bloque de válvulas.
static func _build_thruster_space(s: float) -> Node3D:
	var node := _new_node("ThrusterVisual")

	var body := MeshInstance3D.new()
	body.mesh = _box(Vector3(s * 0.50, s * 0.50, s * 0.34))
	body.position = Vector3(0.0, 0.0, s * 0.10)
	body.material_override = _mat_engine
	node.add_child(body)

	# Válvula anular
	var valve := MeshInstance3D.new()
	valve.mesh = _build_torus_mesh(s * 0.20, s * 0.05, 16, 6)
	valve.rotation = _rot_x(90.0)
	valve.position = Vector3(0.0, 0.0, s * 0.28)
	valve.material_override = _mat_dark
	node.add_child(valve)

	# Tobera truncada hacia -Z
	var bell := MeshInstance3D.new()
	bell.mesh = _cyl(s * 0.16, s * 0.30, s * 0.34, 16)
	bell.rotation = _rot_x(90.0)
	bell.position = Vector3(0.0, 0.0, -s * 0.26)
	bell.material_override = _mat_thrust
	node.add_child(bell)
	return node

# ─── 385 HOVER_BLOCK — footprint (2,1,2) ───────────────────────────────────
## Plato ancho y bajo orientado en Y, con halos de sustentación.
static func _build_hover_block(s: float) -> Node3D:
	var node := _new_node("HoverBlockVisual")
	var c := Vector3(s * 0.5, s * 0.12, s * 0.5)

	var plate := MeshInstance3D.new()
	plate.mesh = _cyl(s * 0.88, s * 0.88, s * 0.26, 28)
	plate.position = c
	plate.material_override = _mat_engine
	node.add_child(plate)

	# Corona emisiva inferior (el chorro de aire)
	var glow := MeshInstance3D.new()
	glow.mesh = _cyl(s * 0.66, s * 0.66, s * 0.06, 28)
	glow.position = c + Vector3(0.0, -s * 0.15, 0.0)
	glow.material_override = _mat_thrust
	node.add_child(glow)

	# Anillo de suspensión superior
	var ring := MeshInstance3D.new()
	ring.mesh = _build_torus_mesh(s * 0.80, s * 0.05, 28, 6)
	ring.position = c + Vector3(0.0, s * 0.14, 0.0)
	ring.material_override = _mat_alloy
	node.add_child(ring)

	# Rejillas de admisión laterales
	for i in 4:
		var ang: float = 45.0 + 90.0 * float(i)
		var vent := MeshInstance3D.new()
		vent.mesh = _box(Vector3(s * 0.10, s * 0.16, s * 0.34))
		vent.position = c + Vector3(cos(deg_to_rad(ang)), 0.0, sin(deg_to_rad(ang))) * s * 0.66
		vent.rotation = Vector3(0.0, deg_to_rad(-ang), 0.0)
		vent.material_override = _mat_dark
		node.add_child(vent)
	return node

# ─── 386 AIR_BALLOON — footprint (2,2,2) ───────────────────────────────────
## Esfera de gas sobre mástil y base de anclaje.
static func _build_air_balloon(s: float) -> Node3D:
	var node := _new_node("AirBalloonVisual")
	var center := Vector3(s * 0.5, 0.0, s * 0.5)

	var envelope := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = s * 0.86
	sph.height = s * 1.60
	sph.radial_segments = 24
	sph.rings = 12
	envelope.mesh = sph
	envelope.position = center + Vector3(0.0, s * 1.30, 0.0)
	envelope.material_override = _mat_alloy
	node.add_child(envelope)

	# Mástil de anclaje
	var mast := MeshInstance3D.new()
	mast.mesh = _cyl(s * 0.08, s * 0.08, s * 0.80, 10)
	mast.position = center + Vector3(0.0, s * 0.40, 0.0)
	mast.material_override = _mat_dark
	node.add_child(mast)

	# Base de sujeción al chasis
	var base := MeshInstance3D.new()
	base.mesh = _box(Vector3(s * 0.70, s * 0.12, s * 0.70))
	base.position = center + Vector3(0.0, s * 0.03, 0.0)
	base.material_override = _mat_engine
	node.add_child(base)

	# Amarras visibles al ecuador de la esfera
	for i in 3:
		var ang: float = 120.0 * float(i)
		var rope := MeshInstance3D.new()
		rope.mesh = _box(Vector3(s * 0.03, s * 0.55, s * 0.03))
		rope.position = center + Vector3(cos(deg_to_rad(ang)), 0.0, sin(deg_to_rad(ang))) * s * 0.55 + Vector3(0.0, s * 0.76, 0.0)
		rope.material_override = _mat_dark
		node.add_child(rope)
	return node

# ─── 387 BUOYANCY_FLOAT — footprint (1,1,2) ────────────────────────────────
## Cilindro vertical de flotación con aletas de desplazamiento.
static func _build_buoyancy_float(s: float) -> Node3D:
	var node := _new_node("BuoyancyFloatVisual")
	var z_mid: float = s * 0.5

	var tank := MeshInstance3D.new()
	tank.mesh = _cyl(s * 0.34, s * 0.34, s * 1.70, 18)
	tank.position = Vector3(0.0, 0.0, z_mid)
	tank.material_override = _mat_engine
	node.add_child(tank)

	# Tapas superior e inferior
	for yy in [-1.0, 1.0]:
		var cap := MeshInstance3D.new()
		cap.mesh = _cyl(s * 0.36, s * 0.30, s * 0.12, 18)
		cap.position = Vector3(0.0, float(yy) * s * 0.88, z_mid)
		cap.material_override = _mat_dark
		node.add_child(cap)

	# Aletas verticales de flotación
	for i in 4:
		var ang: float = 45.0 + 90.0 * float(i)
		var fin := MeshInstance3D.new()
		fin.mesh = _box(Vector3(s * 0.05, s * 0.95, s * 0.30))
		fin.position = Vector3(cos(deg_to_rad(ang)), 0.0, sin(deg_to_rad(ang))) * s * 0.40 + Vector3(0.0, 0.0, z_mid)
		fin.rotation = Vector3(0.0, deg_to_rad(-ang), 0.0)
		fin.material_override = _mat_alloy
		node.add_child(fin)
	return node

# ─── 388 AILERON — footprint (2,1,3) ───────────────────────────────────────
## Placa horizontal fina con borde de ataque grueso y bisagra trasera.
static func _build_aileron(s: float) -> Node3D:
	var node := _new_node("AileronVisual")
	var c := Vector3(s * 0.5, 0.0, s * 1.0)

	var plate := MeshInstance3D.new()
	plate.mesh = _box(Vector3(s * 1.90, s * 0.07, s * 2.60))
	plate.position = c
	plate.material_override = _mat_alloy
	node.add_child(plate)

	# Borde de ataque redondeado
	var edge := MeshInstance3D.new()
	edge.mesh = _cyl(s * 0.07, s * 0.07, s * 1.90, 12)
	edge.rotation = _rot_z(90.0)
	edge.position = c + Vector3(0.0, 0.0, -s * 1.35)
	edge.material_override = _mat_dark
	node.add_child(edge)

	# Bisagra trasera de actuación
	var hinge := MeshInstance3D.new()
	hinge.mesh = _cyl(s * 0.05, s * 0.05, s * 1.90, 10)
	hinge.rotation = _rot_z(90.0)
	hinge.position = c + Vector3(0.0, 0.0, s * 1.24)
	hinge.material_override = _mat_dark
	node.add_child(hinge)

	# Soporte central
	var post := MeshInstance3D.new()
	post.mesh = _box(Vector3(s * 0.22, s * 0.20, s * 0.30))
	post.position = c + Vector3(0.0, -s * 0.10, s * 0.30)
	post.material_override = _mat_engine
	node.add_child(post)
	return node

# ─── 389 WING_FIN — footprint (1,3,2) ──────────────────────────────────────
## Deriva vertical fina con riel superior y base de anclaje.
static func _build_wing_fin(s: float) -> Node3D:
	var node := _new_node("WingFinVisual")
	var c := Vector3(0.0, s * 1.0, s * 0.5)

	var plate := MeshInstance3D.new()
	plate.mesh = _box(Vector3(s * 0.07, s * 2.70, s * 1.85))
	plate.position = c
	plate.material_override = _mat_alloy
	node.add_child(plate)

	# Riel del borde superior
	var rail := MeshInstance3D.new()
	rail.mesh = _box(Vector3(s * 0.12, s * 0.10, s * 1.85))
	rail.position = c + Vector3(0.0, s * 1.38, 0.0)
	rail.material_override = _mat_dark
	node.add_child(rail)

	# Borde de ataque vertical
	var edge := MeshInstance3D.new()
	edge.mesh = _cyl(s * 0.06, s * 0.06, s * 2.70, 12)
	edge.position = c + Vector3(0.0, 0.0, -s * 0.92)
	edge.rotation = Vector3.ZERO
	edge.material_override = _mat_dark
	node.add_child(edge)

	# Base de sujeción al chasis
	var base := MeshInstance3D.new()
	base.mesh = _box(Vector3(s * 0.45, s * 0.14, s * 0.85))
	base.position = Vector3(0.0, -s * 0.10, s * 0.5)
	base.material_override = _mat_engine
	node.add_child(base)
	return node

# ─── 390 SPOILER — footprint (2,1,2) ───────────────────────────────────────
## Placa inclinada ~20° sobre dos soportes (downforce).
static func _build_spoiler(s: float) -> Node3D:
	var node := _new_node("SpoilerVisual")
	var c := Vector3(s * 0.5, s * 0.30, s * 0.5)

	var blade := MeshInstance3D.new()
	blade.mesh = _box(Vector3(s * 1.90, s * 0.08, s * 1.30))
	blade.rotation = Vector3(deg_to_rad(-20.0), 0.0, 0.0)
	blade.position = c
	blade.material_override = _mat_alloy
	node.add_child(blade)

	# Soportes verticales (dos patas)
	for sx in [-1.0, 1.0]:
		var stand := MeshInstance3D.new()
		stand.mesh = _box(Vector3(s * 0.14, s * 0.42, s * 0.30))
		stand.position = Vector3(s * 0.5 + float(sx) * s * 0.72, s * 0.18, s * 0.5)
		stand.material_override = _mat_engine
		node.add_child(stand)

	# Gurney flap trasero
	var flap := MeshInstance3D.new()
	flap.mesh = _box(Vector3(s * 1.90, s * 0.14, s * 0.05))
	flap.rotation = Vector3(deg_to_rad(-20.0), 0.0, 0.0)
	flap.position = c + Vector3(0.0, s * 0.10, s * 0.62)
	flap.material_override = _mat_dark
	node.add_child(flap)
	return node

# ─── 391 GYRO_STABILIZER — footprint (2,2,2) ───────────────────────────────
## Volante de inercia esférico con dos anillos ortogonales y eje de giro.
static func _build_gyro_stabilizer(s: float) -> Node3D:
	var node := _new_node("GyroStabilizerVisual")
	var c := Vector3(s * 0.5, s * 0.5, s * 0.5)

	var core := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = s * 0.48
	sph.height = s * 0.92
	sph.radial_segments = 20
	sph.rings = 10
	core.mesh = sph
	core.position = c
	core.material_override = _mat_engine
	node.add_child(core)

	# Anillo exterior horizontal
	var ring_h := MeshInstance3D.new()
	ring_h.mesh = _build_torus_mesh(s * 0.82, s * 0.06, 28, 8)
	ring_h.position = c
	ring_h.material_override = _mat_alloy
	node.add_child(ring_h)

	# Anillo interior vertical
	var ring_v := MeshInstance3D.new()
	ring_v.mesh = _build_torus_mesh(s * 0.66, s * 0.05, 24, 8)
	ring_v.rotation = _rot_x(90.0)
	ring_v.position = c
	ring_v.material_override = _mat_thrust
	node.add_child(ring_v)

	# Eje de giro horizontal
	var axle := MeshInstance3D.new()
	axle.mesh = _cyl(s * 0.06, s * 0.06, s * 1.60, 10)
	axle.rotation = _rot_z(90.0)
	axle.position = c
	axle.material_override = _mat_dark
	node.add_child(axle)
	return node

# ─── 392 AIR_CONTROL — footprint (1,1,1) ───────────────────────────────────
## Caja compacta con aletas laterales de par aéreo.
static func _build_air_control(s: float) -> Node3D:
	var node := _new_node("AirControlVisual")

	var body := MeshInstance3D.new()
	body.mesh = _box(Vector3(s * 0.46, s * 0.46, s * 0.62))
	body.material_override = _mat_engine
	node.add_child(body)

	# Aletas laterales
	for sx in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		fin.mesh = _box(Vector3(s * 0.30, s * 0.06, s * 0.50))
		fin.position = Vector3(float(sx) * s * 0.36, 0.0, 0.0)
		fin.rotation = Vector3(0.0, 0.0, deg_to_rad(-12.0 * float(sx)))
		fin.material_override = _mat_alloy
		node.add_child(fin)

	# Tapa superior con indicador
	var top := MeshInstance3D.new()
	top.mesh = _cyl(s * 0.14, s * 0.14, s * 0.06, 14)
	top.position = Vector3(0.0, s * 0.25, 0.0)
	top.material_override = _mat_thrust
	node.add_child(top)
	return node

# ─── 393 STEER_SQUEEZER — footprint (1,1,1) ────────────────────────────────
## Caja con flecha direccional que anticipa el recorte de ángulo.
static func _build_steer_squeezer(s: float) -> Node3D:
	var node := _new_node("SteerSqueezerVisual")

	var body := MeshInstance3D.new()
	body.mesh = _box(Vector3(s * 0.52, s * 0.42, s * 0.52))
	body.material_override = _mat_engine
	node.add_child(body)

	# Punta de flecha hacia adelante (-Z) hecha con prisma piramidal
	var tip := MeshInstance3D.new()
	tip.mesh = _cyl(0.0, s * 0.22, s * 0.24, 4)
	tip.rotation = _rot_x(-90.0)
	tip.position = Vector3(0.0, s * 0.06, -s * 0.36)
	tip.material_override = _mat_thrust
	node.add_child(tip)

	# Barra indicadora longitudinal
	var bar := MeshInstance3D.new()
	bar.mesh = _box(Vector3(s * 0.08, s * 0.05, s * 0.34))
	bar.position = Vector3(0.0, s * 0.24, -s * 0.06)
	bar.material_override = _mat_alloy
	node.add_child(bar)
	return node

# ─── 394 SENSOR_SPEED — footprint (1,1,1) ──────────────────────────────────
## Caja de instrumentación con lente frontal (radar de velocidad).
static func _build_sensor_speed(s: float) -> Node3D:
	var node := _new_node("SensorSpeedVisual")
	node.add_child(_make_sensor_body(s, 0.50, 0.40, 0.56, _mat_sensor))
	node.add_child(_make_lens(Vector3(0.0, 0.0, -s * 0.30), s * 0.13, s * 0.07, _mat_thrust))
	return node

# ─── 395 SENSOR_ANGLE — footprint (1,1,1) ──────────────────────────────────
## Caja con cono de medición inclinado (giróscopo/ángulo).
static func _build_sensor_angle(s: float) -> Node3D:
	var node := _new_node("SensorAngleVisual")
	node.add_child(_make_sensor_body(s, 0.46, 0.46, 0.46, _mat_sensor))

	var probe := MeshInstance3D.new()
	probe.mesh = _cyl(s * 0.18, s * 0.05, s * 0.30, 12)
	probe.position = Vector3(0.0, s * 0.28, -s * 0.06)
	probe.rotation = Vector3(deg_to_rad(-35.0), 0.0, 0.0)
	probe.material_override = _mat_alloy
	node.add_child(probe)

	var eye := MeshInstance3D.new()
	eye.mesh = _cyl(0.0, s * 0.06, s * 0.06, 10)
	eye.rotation = _rot_x(-90.0)
	eye.position = Vector3(0.0, s * 0.05, -s * 0.26)
	eye.material_override = _mat_thrust
	node.add_child(eye)
	return node

# ─── 396 SENSOR_ALTITUDE — footprint (1,1,1) ───────────────────────────────
## Caja con antena vertical y bulbo (altímetro/barómetro).
static func _build_sensor_altitude(s: float) -> Node3D:
	var node := _new_node("SensorAltitudeVisual")
	node.add_child(_make_sensor_body(s, 0.44, 0.36, 0.44, _mat_sensor))

	var mast := MeshInstance3D.new()
	mast.mesh = _cyl(s * 0.04, s * 0.04, s * 0.46, 8)
	mast.position = Vector3(0.0, s * 0.36, 0.0)
	mast.material_override = _mat_dark
	node.add_child(mast)

	var bulb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = s * 0.09
	sph.height = s * 0.18
	sph.radial_segments = 12
	sph.rings = 6
	bulb.mesh = sph
	bulb.position = Vector3(0.0, s * 0.62, 0.0)
	bulb.material_override = _mat_thrust
	node.add_child(bulb)

	# Aleta de deriva pequeña para orientación visual
	var vane := MeshInstance3D.new()
	vane.mesh = _box(Vector3(s * 0.04, s * 0.26, s * 0.22))
	vane.position = Vector3(0.0, s * 0.30, s * 0.10)
	vane.material_override = _mat_alloy
	node.add_child(vane)
	return node

# ─── 397 LOGIC_AND — footprint (1,1,1) ─────────────────────────────────────
## Compuerta AND: caja con dos barras paralelas (dos entradas que coinciden).
static func _build_logic_and(s: float) -> Node3D:
	var node := _new_node("LogicAndVisual")
	node.add_child(_make_sensor_body(s, 0.50, 0.42, 0.50, _mat_sensor))

	# Tapa en "D": placa superior que remata la silueta AND
	var lid := MeshInstance3D.new()
	lid.mesh = _box(Vector3(s * 0.34, s * 0.05, s * 0.30))
	lid.position = Vector3(0.0, s * 0.24, 0.0)
	lid.material_override = _mat_alloy
	node.add_child(lid)

	for sx in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		bar.mesh = _box(Vector3(s * 0.10, s * 0.28, s * 0.05))
		bar.position = Vector3(float(sx) * s * 0.11, s * 0.03, -s * 0.27)
		bar.material_override = _mat_thrust
		node.add_child(bar)

	# Salida trasera marcada
	var out := MeshInstance3D.new()
	out.mesh = _box(Vector3(s * 0.16, s * 0.06, s * 0.05))
	out.position = Vector3(0.0, 0.0, s * 0.27)
	out.material_override = _mat_alloy
	node.add_child(out)
	return node

# ─── 398 LOGIC_OR — footprint (1,1,1) ──────────────────────────────────────
## Compuerta OR: caja con unión en V de dos entradas.
static func _build_logic_or(s: float) -> Node3D:
	var node := _new_node("LogicOrVisual")
	node.add_child(_make_sensor_body(s, 0.50, 0.42, 0.50, _mat_sensor))

	# Cuernos de la "V" elevados para separar la silueta de AND
	for sx in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		leg.mesh = _box(Vector3(s * 0.07, s * 0.30, s * 0.06))
		leg.rotation = Vector3(0.0, 0.0, deg_to_rad(28.0 * float(sx)))
		leg.position = Vector3(float(sx) * s * 0.15, s * 0.20, -s * 0.24)
		leg.material_override = _mat_alloy
		node.add_child(leg)

	var core := MeshInstance3D.new()
	core.mesh = _cyl(s * 0.11, s * 0.11, s * 0.06, 12)
	core.rotation = _rot_x(90.0)
	core.position = Vector3(0.0, s * 0.20, -s * 0.28)
	core.material_override = _mat_thrust
	node.add_child(core)
	return node

# ─── 399 LOGIC_NOT — footprint (1,1,1) ─────────────────────────────────────
## Compuerta NOT: caja con un único indicador invertido (faro trasero).
static func _build_logic_not(s: float) -> Node3D:
	var node := _new_node("LogicNotVisual")
	node.add_child(_make_sensor_body(s, 0.50, 0.42, 0.50, _mat_sensor))

	var ring := MeshInstance3D.new()
	ring.mesh = _build_torus_mesh(s * 0.15, s * 0.04, 14, 6)
	ring.rotation = _rot_x(90.0)
	ring.position = Vector3(0.0, 0.0, -s * 0.27)
	ring.material_override = _mat_thrust
	node.add_child(ring)

	var pin := MeshInstance3D.new()
	pin.mesh = _box(Vector3(s * 0.24, s * 0.04, s * 0.04))
	pin.position = Vector3(0.0, s * 0.24, 0.0)
	pin.material_override = _mat_alloy
	node.add_child(pin)
	return node

# ─── Helpers de construcción ───────────────────────────────────────────────
static func _new_node(node_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	return node

static func _box(size: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = size
	return bm

static func _cyl(top_radius: float, bottom_radius: float, height: float, segments: int = 16) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = top_radius
	cm.bottom_radius = bottom_radius
	cm.height = height
	cm.radial_segments = segments
	return cm

## Tobera emisiva: campana truncada apuntando hacia +Z.
static func _make_nozzle(pos: Vector3, r_front: float, r_back: float, length: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _cyl(r_front, r_back, length, 18)
	mi.rotation = _rot_x(90.0)
	mi.position = pos
	mi.material_override = mat
	return mi

## Cuerpo prismático de sensor centrado en el origen del bloque.
static func _make_sensor_body(s: float, sx: float, sy: float, sz: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _box(Vector3(s * sx, s * sy, s * sz))
	mi.material_override = mat
	return mi

## Lente circular enfrentada a -Z.
static func _make_lens(pos: Vector3, radius: float, depth: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _cyl(radius, radius, depth, 14)
	mi.rotation = _rot_x(90.0)
	mi.position = pos
	mi.material_override = mat
	return mi

static func _rot_x(deg: float) -> Vector3:
	return Vector3(deg_to_rad(deg), 0.0, 0.0)

static func _rot_z(deg: float) -> Vector3:
	return Vector3(0.0, 0.0, deg_to_rad(deg))

## Toro procedural (anillos de cardán, volante de inercia, válvulas).
static func _build_torus_mesh(ring_radius: float, tube_radius: float, major_seg: int = 24, minor_seg: int = 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var major: int = maxi(3, major_seg)
	var minor: int = maxi(3, minor_seg)
	var step_u: float = TAU / float(major)
	var step_v: float = TAU / float(minor)

	for i in major:
		var u0: float = float(i) * step_u
		var u1: float = float(i + 1) * step_u
		for j in minor:
			var v0: float = float(j) * step_v
			var v1: float = float(j + 1) * step_v
			var p00 := _torus_point(u0, v0, ring_radius, tube_radius)
			var p10 := _torus_point(u1, v0, ring_radius, tube_radius)
			var p11 := _torus_point(u1, v1, ring_radius, tube_radius)
			var p01 := _torus_point(u0, v1, ring_radius, tube_radius)
			_torus_tri(st, p00, p10, p11, u0, v0, u1, v0, u1, v1, ring_radius, tube_radius)
			_torus_tri(st, p00, p11, p01, u0, v0, u1, v1, u0, v1, ring_radius, tube_radius)
	return st.commit()

static func _torus_point(u: float, v: float, ring_radius: float, tube_radius: float) -> Vector3:
	var cu: float = cos(u)
	var su: float = sin(u)
	var r: float = ring_radius + tube_radius * cos(v)
	return Vector3(cu * r, tube_radius * sin(v), su * r)

static func _torus_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ua: float, va: float, ub: float, vb: float, uc: float, vc: float,
		ring_radius: float, tube_radius: float) -> void:
	_torus_vertex(st, a, ua, va, ring_radius, tube_radius)
	_torus_vertex(st, b, ub, vb, ring_radius, tube_radius)
	_torus_vertex(st, c, uc, vc, ring_radius, tube_radius)

static func _torus_vertex(st: SurfaceTool, p: Vector3, u: float, v: float,
		ring_radius: float, tube_radius: float) -> void:
	var center := Vector3(cos(u) * ring_radius, 0.0, sin(u) * ring_radius)
	var n: Vector3 = (p - center).normalized()
	st.set_normal(n)
	st.add_vertex(p)

# ─── Wave 2 — Agua (400..401) ──────────────────────────────────────────────
## Pontón 1×1: bloque amarillo con líneas/cantoneras grises en las esquinas.
static func _build_pontoon_1x1(s: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Pontoon1x1"

	var body := MeshInstance3D.new()
	body.name = "Body"
	var bm := BoxMesh.new()
	bm.size = Vector3(s * 0.94, s * 0.94, s * 0.94)
	body.mesh = bm
	body.material_override = _mat_yellow
	root.add_child(body)

	var edge_t: float = s * 0.08
	var half: float = s * 0.46
	# 4 esquinas verticales grises
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var strip := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(edge_t, s * 0.98, edge_t)
			strip.mesh = sm
			strip.material_override = _mat_corner_gray
			strip.position = Vector3(sx * half, 0.0, sz * half)
			root.add_child(strip)
	# 4 líneas horizontales superiores e inferiores (X y Z)
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var bx := MeshInstance3D.new()
			var bxm := BoxMesh.new()
			bxm.size = Vector3(s * 0.98, edge_t, edge_t)
			bx.mesh = bxm
			bx.material_override = _mat_corner_gray
			bx.position = Vector3(0.0, sy * half, sz * half)
			root.add_child(bx)
		for sx in [-1.0, 1.0]:
			var bz := MeshInstance3D.new()
			var bzm := BoxMesh.new()
			bzm.size = Vector3(edge_t, edge_t, s * 0.98)
			bz.mesh = bzm
			bz.material_override = _mat_corner_gray
			bz.position = Vector3(sx * half, sy * half, 0.0)
			root.add_child(bz)
	return root

## Turbina de agua: cuerpo amarillo cilíndrico con toma frontal oscura y hélice/tobera trasera (+Z).
static func _build_water_turbine(s: float) -> Node3D:
	var root := Node3D.new()
	root.name = "WaterTurbine"

	# Carcasa amarilla horizontal (eje Z)
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	var hm := CylinderMesh.new()
	hm.top_radius = s * 0.34
	hm.bottom_radius = s * 0.38
	hm.height = s * 0.80
	hm.radial_segments = 16
	hull.mesh = hm
	hull.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	hull.material_override = _mat_yellow
	root.add_child(hull)

	# Soporte superior para anclarlo al chasis
	var mount := MeshInstance3D.new()
	mount.name = "Mount"
	var mm := BoxMesh.new()
	mm.size = Vector3(s * 0.42, s * 0.24, s * 0.56)
	mount.mesh = mm
	mount.position = Vector3(0.0, s * 0.36, 0.0)
	mount.material_override = _mat_corner_gray
	root.add_child(mount)

	# Anillo oscuro de tobera trasera (+Z)
	var shroud := MeshInstance3D.new()
	shroud.name = "Nozzle"
	var sm := CylinderMesh.new()
	sm.top_radius = s * 0.30
	sm.bottom_radius = s * 0.30
	sm.height = s * 0.16
	sm.radial_segments = 16
	shroud.mesh = sm
	shroud.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	shroud.position = Vector3(0.0, 0.0, s * 0.40)
	shroud.material_override = _mat_dark
	root.add_child(shroud)

	# Aspas/núcleo de la turbina en +Z. Se agrupan bajo "Rotor" para que el
	# provider pueda girarlas sobre su eje Z sin mover la carcasa (Agua F4).
	var rotor := Node3D.new()
	rotor.name = "Rotor"
	rotor.position = Vector3(0.0, 0.0, s * 0.42)
	root.add_child(rotor)

	var hub := MeshInstance3D.new()
	hub.name = "ImpellerHub"
	var hubm := CylinderMesh.new()
	hubm.top_radius = s * 0.09
	hubm.bottom_radius = s * 0.12
	hubm.height = s * 0.22
	hub.mesh = hubm
	hub.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	hub.material_override = _mat_alloy
	rotor.add_child(hub)

	for i in 3:
		var blade := MeshInstance3D.new()
		var blm := BoxMesh.new()
		blm.size = Vector3(s * 0.48, s * 0.05, s * 0.08)
		blade.mesh = blm
		blade.rotation_degrees = Vector3(20.0, 0.0, float(i) * 60.0)
		blade.material_override = _mat_corner_gray
		rotor.add_child(blade)

	return root

## Motor fuera de borda (2 bloques de alto: bloque principal y=0 es la
## carcasa/anclaje; la columna y hélice bajan al bloque vecino inferior y=-s).
static func _build_outboard_motor(s: float) -> Node3D:
	var root := Node3D.new()
	root.name = "OutboardMotor"

	# Cabezal superior amarillo (bloque principal, centrado en y = 0)
	var cowl := MeshInstance3D.new()
	cowl.name = "Cowling"
	var cm := BoxMesh.new()
	cm.size = Vector3(s * 0.72, s * 0.78, s * 0.86)
	cowl.mesh = cm
	cowl.position = Vector3(0.0, s * 0.02, s * 0.04)
	cowl.material_override = _mat_yellow
	root.add_child(cowl)

	# Tapa oscura superior (toma de aire)
	var cap := MeshInstance3D.new()
	cap.name = "AirIntakeCap"
	var capm := BoxMesh.new()
	capm.size = Vector3(s * 0.56, s * 0.14, s * 0.62)
	cap.mesh = capm
	cap.position = Vector3(0.0, s * 0.44, s * 0.02)
	cap.material_override = _mat_dark
	root.add_child(cap)

	# Franja gris lateral de detalle en la carcasa
	var stripe := MeshInstance3D.new()
	stripe.name = "CowlingStripe"
	var stm := BoxMesh.new()
	stm.size = Vector3(s * 0.76, s * 0.14, s * 0.88)
	stripe.mesh = stm
	stripe.position = Vector3(0.0, -s * 0.10, s * 0.04)
	stripe.material_override = _mat_corner_gray
	root.add_child(stripe)

	# Soporte de anclaje al casco (-Z, en el bloque principal y=0)
	var clamp_b := MeshInstance3D.new()
	clamp_b.name = "TransomClamp"
	var cbm := BoxMesh.new()
	cbm.size = Vector3(s * 0.44, s * 0.42, s * 0.28)
	clamp_b.mesh = cbm
	clamp_b.position = Vector3(0.0, -s * 0.24, -s * 0.34)
	clamp_b.material_override = _mat_corner_gray
	root.add_child(clamp_b)

	# Columna / pata vertical (baja hacia el bloque vecino inferior y=-s)
	var leg := MeshInstance3D.new()
	leg.name = "ShaftLeg"
	var lm := BoxMesh.new()
	lm.size = Vector3(s * 0.30, s * 0.92, s * 0.44)
	leg.mesh = lm
	leg.position = Vector3(0.0, -s * 0.78, s * 0.02)
	leg.material_override = _mat_engine
	root.add_child(leg)

	# Placa anticavitación horizontal (bloque vecino inferior)
	var plate := MeshInstance3D.new()
	plate.name = "AntiCavPlate"
	var pm := BoxMesh.new()
	pm.size = Vector3(s * 0.52, s * 0.06, s * 0.62)
	plate.mesh = pm
	plate.position = Vector3(0.0, -s * 1.06, s * 0.12)
	plate.material_override = _mat_corner_gray
	root.add_child(plate)

	# Caja de engranajes inferior (torpedo, bloque vecino inferior)
	var lower := MeshInstance3D.new()
	lower.name = "LowerUnit"
	var lowm := CylinderMesh.new()
	lowm.top_radius = s * 0.16
	lowm.bottom_radius = s * 0.19
	lowm.height = s * 0.64
	lowm.radial_segments = 14
	lower.mesh = lowm
	lower.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	lower.position = Vector3(0.0, -s * 1.24, s * 0.08)
	lower.material_override = _mat_dark
	root.add_child(lower)

	# Quilla / timón inferior (skeg)
	var skeg := MeshInstance3D.new()
	skeg.name = "Skeg"
	var skm := BoxMesh.new()
	skm.size = Vector3(s * 0.07, s * 0.22, s * 0.34)
	skeg.mesh = skm
	skeg.position = Vector3(0.0, -s * 1.38, s * 0.06)
	skeg.material_override = _mat_corner_gray
	root.add_child(skeg)

	# Hélice trasera de 3 aspas (+Z, en el bloque vecino inferior). Agrupada
	# bajo "Rotor" para girarla sobre su eje Z (Agua F4).
	var rotor := Node3D.new()
	rotor.name = "Rotor"
	rotor.position = Vector3(0.0, -s * 1.24, s * 0.42)
	root.add_child(rotor)

	var hub := MeshInstance3D.new()
	hub.name = "PropHub"
	var hubm := CylinderMesh.new()
	hubm.top_radius = s * 0.07
	hubm.bottom_radius = s * 0.10
	hubm.height = s * 0.16
	hub.mesh = hubm
	hub.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	hub.material_override = _mat_alloy
	rotor.add_child(hub)

	for i in 3:
		var blade := MeshInstance3D.new()
		var blm := BoxMesh.new()
		blm.size = Vector3(s * 0.44, s * 0.045, s * 0.07)
		blade.mesh = blm
		blade.position = Vector3(0.0, 0.0, s * 0.02)
		blade.rotation_degrees = Vector3(22.0, 0.0, float(i) * 60.0)
		blade.material_override = _mat_yellow
		rotor.add_child(blade)

	return root
